import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { containedPath, writeGenerated } from "$project/scripts/cactbot/files";
import {
  extractResources,
  inspectTimeline,
  inspectTriggers as inspectTriggerFile,
} from "$project/scripts/cactbot/inspect";
import { inspectEncounter, renderReport } from "$project/scripts/cactbot/report";
import { type Source, parseSource } from "$project/scripts/cactbot/static-source";
import { resourceCatalog } from "$project/scripts/cactbot/trigger-messages";
import { parse } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const inspectTriggers = (source: Source) => inspectTriggerFile(parseSource(source));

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
  it("extracts literal outputs without a selection list or executing other expressions", () => {
    const extracted = extractResources(outputs),
      catalog = parse(resourceCatalog(extracted.messages, "en"));
    expect(extracted.messages).toMatchObject([
      { key: "aoe", path: outputs.path, line: 2 },
      { key: "named", variables: ["player"], path: outputs.path, line: 3 },
    ]);
    expect(catalog).toEqual({ messages: { aoe: "AoE", named: 'Stack on \n"{{player}}"' } });
    expect(parse(resourceCatalog(extracted.messages, "ko"))).toEqual({
      messages: { aoe: "전체 공격", named: '"{{player}}" 쉐어' },
    });
    expect(extracted.diagnostics).toMatchObject([{ key: "computed" }]);
  });

  it("reports missing locales and rejects duplicate top-level properties", () => {
    const extracted = extractResources({
      path: "bad.ts",
      source: "export default { text: { en: 'English' } };",
    });
    expect(extracted.messages).toMatchObject([{ key: "text", translations: { en: "English" } }]);
    expect(extracted.diagnostics).toMatchObject([{ key: "text", reason: "Missing ko text" }]);
    expect(() =>
      extractResources({ path: "duplicate.ts", source: "export default { text: 1, text: 2 };" }),
    ).toThrow("Duplicate object properties");
  });

  it("keeps complex interpolation for review without emitting broken catalog messages", () => {
    const extracted = extractResources({
      path: "expression.ts",
      source: "export default { message: { en: '${player.name}', ko: '${player.name}' } };",
    });
    expect(extracted.messages).toMatchObject([{ key: "message", variables: ["player.name"] }]);
    expect(extracted.diagnostics).toHaveLength(2);
    expect(parse(resourceCatalog(extracted.messages, "en"))).toEqual({ messages: {} });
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

  it("validates the whole source without executing it or requiring its type dependencies", () => {
    const source = {
        path: "in-memory.ts",
        source: `import type { Missing } from './not-installed';
          throw new Error('must not execute');
          const value: number = 'a semantic error is outside static inspection';
          export default { aoe: { en: 'Hit', ko: '공격' } };`,
      },
      extracted = extractResources(source);
    expect(parse(resourceCatalog(extracted.messages, "en"))).toEqual({ messages: { aoe: "Hit" } });
    expect(() =>
      extractResources({ ...source, source: source.source + "\nconst broken = ;" }),
    ).toThrow("Expression expected");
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
      result = inspectEncounter(parseSource(source), { path: "responses.txt", source: "" }),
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
          parseSource({
            path: `${name}.ts`,
            source: `const t = { id: '${name}', triggers: [{ id: 'pending', condition: () => true }] };`,
          }),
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

describe("draft output files", () => {
  it("writes and checks drafts without a manifest", async () => {
    const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-")),
      files = { "a.toml": "a = 1\n" };
    try {
      await writeGenerated(directory, files);
      await expect(writeGenerated(directory, files, { check: true })).resolves.toBeUndefined();
      await expect(readFile(path.join(directory, "import.toml"), "utf8")).rejects.toMatchObject({
        code: "ENOENT",
      });
      await expect(
        writeGenerated(directory, { "missing.toml": "a = 1\n" }, { check: true }),
      ).rejects.toThrow("missing or stale");
      await expect(readFile(path.join(directory, "missing.toml"), "utf8")).rejects.toMatchObject({
        code: "ENOENT",
      });
    } finally {
      await rm(directory, { recursive: true });
    }
  });

  it("preflights existing files and permits explicit replacement without ownership bookkeeping", async () => {
    const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-"));
    try {
      await writeGenerated(directory, { "a.toml": "a = 1\n", "b.toml": "b = 1\n" });
      await writeFile(containedPath(directory, "b.toml"), "manual edit");
      await expect(
        writeGenerated(directory, { "new.toml": "new = 1\n", "b.toml": "b = 2\n" }),
      ).rejects.toThrow("--force");
      expect(await readFile(containedPath(directory, "a.toml"), "utf8")).toBe("a = 1\n");
      expect(await readFile(containedPath(directory, "b.toml"), "utf8")).toBe("manual edit");
      await expect(readFile(path.join(directory, "new.toml"), "utf8")).rejects.toMatchObject({
        code: "ENOENT",
      });
      await writeGenerated(directory, { "b.toml": "b = 2\n" }, { force: true });
      expect(await readFile(containedPath(directory, "b.toml"), "utf8")).toBe("b = 2\n");
      await expect(
        writeGenerated(directory, { "b.toml": "b = 3\n" }, { check: true, force: true }),
      ).rejects.toThrow("missing or stale");
      expect(await readFile(containedPath(directory, "b.toml"), "utf8")).toBe("b = 2\n");
    } finally {
      await rm(directory, { recursive: true });
    }
  });

  it("allows dot-prefixed names while rejecting paths outside the selected directory", () => {
    expect(() => containedPath("D:/import", "../private.txt")).toThrow("must stay within");
    expect(() => containedPath("D:/import", ".")).toThrow("must stay within");
    expect(() => containedPath("D:/import", "..")).toThrow("must stay within");
    expect(() => containedPath("D:/import", "../import-other/private.txt")).toThrow(
      "must stay within",
    );
    expect(containedPath("D:/import", "..notes.txt")).toBe(
      path.resolve("D:/import", "..notes.txt"),
    );
  });
});
