import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { containedPath, hash, writeGenerated } from "$project/scripts/cactbot/files";
import {
  extractResources,
  inspectTimeline,
  inspectTriggers,
  resourceCatalog,
} from "$project/scripts/cactbot/inspect";
import { inspectEncounter, renderReport } from "$project/scripts/cactbot/report";
import { parse } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const outputs = {
  path: "resources/outputs.ts",
  // Synthetic values check extraction, escaping and interpolation without the upstream checkout.
  source: `export default {
    aoe: { en: 'AoE', ko: '전체 공격' },
    named: { en: 'Stack on \\n"\${player}"', ko: '"\${player}" 쉐어' },
    computed: (() => { throw new Error('must not execute'); })(),
  } as const;`,
};

describe("cactbot static extraction", () => {
  it("extracts selected literal outputs without executing other expressions", () => {
    const entries = extractResources(outputs, { stack: "named" }),
      catalog = parse(resourceCatalog(entries, "en"));
    expect(entries).toMatchObject([
      { key: "stack", upstreamKey: "named", path: outputs.path, line: 3 },
    ]);
    expect(catalog).toEqual({ messages: { stack: 'Stack on \n"{{player}}"' } });
    expect(parse(resourceCatalog(entries, "ko"))).toEqual({
      messages: { stack: '"{{player}}" 쉐어' },
    });
  });

  it("rejects missing locales, computed outputs and duplicate properties", () => {
    expect(() => extractResources(outputs, { missing: "absent" })).toThrow("Missing global output");
    expect(() => extractResources(outputs, { computed: "computed" })).toThrow(
      "Static extraction cannot evaluate",
    );
    expect(() =>
      extractResources(
        { path: "bad.ts", source: "export default { text: { en: 'English' } };" },
        { text: "text" },
      ),
    ).toThrow("ko");
    expect(() =>
      extractResources(
        { path: "duplicate.ts", source: "export default { text: 1, text: 2 };" },
        { text: "text" },
      ),
    ).toThrow("Duplicate object properties");
  });

  it("rejects interpolation expressions rather than leaving broken messages", () => {
    const entries = extractResources(
      {
        path: "expression.ts",
        source: "export default { message: { en: '${player.name}', ko: '${player.name}' } };",
      },
      { message: "message" },
    );
    expect(() => resourceCatalog(entries, "en")).toThrow("Unsupported interpolation");
  });

  it("accounts for dynamic fields and unresolved trigger spreads", () => {
    const source = {
        path: "fight.ts",
        source: `const triggerSet = {
        id: 'Fight', zoneId: ZoneId.Example,
        triggers: [{ id: 'Shared', response: Responses.aoe(), netRegex: { id: ['1234', '5678'] } }, ...external],
      };`,
      },
      result = inspectTriggers(source);
    expect(result.triggers).toHaveLength(2);
    expect(result.triggers[0]?.fields).toContainEqual(
      expect.objectContaining({
        name: "response",
        kind: "code",
      }),
    );
    expect(result.triggers[0]?.fields).toContainEqual(
      expect.objectContaining({
        name: "netRegex",
        kind: "literal",
        value: { id: ["1234", "5678"] },
      }),
    );
    expect(result.triggers[1]?.unresolved).toBe("...external");
    expect(result.fields).toContainEqual(expect.objectContaining({ name: "zoneId", kind: "code" }));
  });

  it("rejects invalid syntax and ambiguous or computed trigger sets", () => {
    expect(() => inspectTriggers({ path: "broken.ts", source: "const t = { triggers: [" })).toThrow(
      "expected",
    );
    expect(() =>
      inspectTriggers({
        path: "two.ts",
        source: "const a = {triggers: []}; const b = {triggers: []};",
      }),
    ).toThrow("found 2");
    expect(() =>
      inspectTriggers({ path: "computed.ts", source: "const a = {triggers: createTriggers()};" }),
    ).toThrow("literal array");
  });

  it.each([
    ["Responses.aoe()", "responses.aoe()"],
    ["Responses.knockback()", "responses.knockback()"],
    ["Responses.goLeftThenRight()", "responses.leftThenRight()"],
    ["Responses.goRightThenLeft()", "responses.rightThenLeft()"],
    ["Responses.tankBuster()", "responses.tankBuster()"],
    ["Responses.stackMarkerOn()", "responses.stack()"],
  ])("reports the reviewed authoring path for %s", (expression, expected) => {
    const source = {
        path: "responses.ts",
        source: `const t = { triggers: [{ id: 'response', response: ${expression} }] };`,
      },
      result = inspectEncounter(source, { path: "responses.txt", source: "" }),
      report = renderReport({ example: result }, []),
      field = result.triggers[0]?.fields.find(({ name }) => name === "response");
    expect(field).toMatchObject({ name: "response", kind: "code" });
    expect(field?.implementation).toContain(expected);
    expect(report).toContain("Verify the imported Responses binding");
  });

  it.each([
    ["Responses.tankBuster('alarm')", "arguments require reviewed adaptation"],
    ["Responses.aoe(computeSeverity())", "arguments require reviewed adaptation"],
    ["Responses.unknown()", "Unsupported Responses.unknown factory"],
    ["Responses['aoe']()", "Unsupported response expression"],
    ["Responses?.aoe()", "Unsupported response expression"],
    ["(() => { throw new Error('must not execute'); })()", "Unsupported response expression"],
  ])("keeps unsupported response syntax accountable: %s", (expression, expected) => {
    const result = inspectTriggers({
        path: "unsupported.ts",
        source: `const t = { triggers: [{ response: ${expression} }] };`,
      }),
      field = result.triggers[0]?.fields.find(({ name }) => name === "response");
    expect(field?.implementation).toContain(expected);
  });

  it("accepts quoted TypeScript property names through the same AST path", () => {
    const result = inspectTriggers({
      path: "quoted.ts",
      source: `const t = { 'triggers': [{ 'id': 'Quoted', 'type': 'Ability' }] };`,
    });
    expect(result.triggers[0]?.fields).toContainEqual(
      expect.objectContaining({ name: "id", kind: "literal", value: "Quoted" }),
    );
  });

  it("keeps every active timeline line, including inline comments and flow syntax", () => {
    const result = inspectTimeline({
      path: "fight.txt",
      source:
        '# heading\r\n\r\nhideall "--sync--"\r\n0 "Hit" # Ability disabled\r\n10 label "loop"\r\n20 "Hit" forcejump "loop"\r\nunknown syntax\r\n',
    });
    expect(result.map(({ line }) => line)).toEqual([3, 4, 5, 6, 7]);
    expect(result[1]?.source).toBe('0 "Hit" # Ability disabled');
    expect(result.map(({ status }) => status)).toEqual(
      Array.from({ length: 5 }, () => "requires-conversion"),
    );
  });

  it.each(["alpha", "beta"])(
    "uses the same inspection path for %s without encounter-specific switches",
    (name) => {
      const result = inspectEncounter(
          {
            path: `${name}.ts`,
            source: `const t = { id: '${name}', triggers: [{ id: 'pending', condition: () => true }] };`,
          },
          { path: `${name}.txt`, source: '1 "Hit"' },
        ),
        report = renderReport({ [name]: result }, []);
      expect(result.triggers).toHaveLength(1);
      expect(report).toContain("condition");
      expect(report).toContain("unavailable identity");
      expect(report).toContain("inspection and global-text extraction only");
    },
  );
});

describe("generated file ownership", () => {
  it("keeps provenance and output ownership together and refuses edited metadata", async () => {
    const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-")),
      files = { "a.toml": "a = 1\n" },
      metadata = { source: { revision: "before" }, conversion: { rows: [{ line: 1 }] } };
    try {
      await writeGenerated(directory, files, metadata, false);
      const manifestPath = containedPath(directory, "import.toml"),
        manifest = await readFile(manifestPath, "utf8");
      expect(parse(manifest)).toMatchObject({
        metadata,
        files: { "a.toml": hash(files["a.toml"]) },
      });
      await writeFile(manifestPath, manifest.replace("checksum =", "checksum    ="));
      await expect(writeGenerated(directory, files, metadata, true)).resolves.toBeUndefined();
      await expect(
        writeGenerated(directory, files, { source: { revision: "after" } }, true),
      ).rejects.toThrow("manifest is stale");
      await writeFile(manifestPath, manifest.replace('revision = "before"', 'revision = "manual"'));
      await expect(
        writeGenerated(directory, { "a.toml": "a = 2\n" }, metadata, false),
      ).rejects.toThrow("were edited");
      expect(await readFile(containedPath(directory, "a.toml"), "utf8")).toBe(files["a.toml"]);
    } finally {
      await rm(directory, { recursive: true });
    }
  });

  it("reserves the manifest filename so generated content cannot overwrite it", async () => {
    const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-"));
    try {
      await expect(
        writeGenerated(directory, { "import.toml": "content" }, {}, false),
      ).rejects.toThrow("reserved");
    } finally {
      await rm(directory, { recursive: true });
    }
  });

  it("checks reproducibility and refuses manual edits before writing any output", async () => {
    const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-"));
    try {
      await writeGenerated(directory, { "a.toml": "a = 1\n", "b.toml": "b = 1\n" }, {}, false);
      await expect(
        writeGenerated(directory, { "a.toml": "a = 1\n", "b.toml": "b = 1\n" }, {}, true),
      ).resolves.toBeUndefined();
      await writeFile(containedPath(directory, "b.toml"), "manual edit");
      await expect(
        writeGenerated(directory, { "a.toml": "a = 2\n", "b.toml": "b = 2\n" }, {}, false),
      ).rejects.toThrow("edited or unmanaged");
      expect(await readFile(containedPath(directory, "a.toml"), "utf8")).toBe("a = 1\n");
      await expect(writeGenerated(directory, { "a.toml": "a = 2\n" }, {}, true)).rejects.toThrow(
        "missing or stale",
      );
    } finally {
      await rm(directory, { recursive: true });
    }
  });

  it("rejects paths outside the selected directory", () => {
    expect(() => containedPath("D:/import", "../private.txt")).toThrow("must stay within");
    expect(() => containedPath("D:/import", ".")).toThrow("must stay within");
  });
});
