import { parseSource } from "$project/scripts/cactbot/static-source";
import { extractTriggerMessages, resourceCatalog } from "$project/scripts/cactbot/trigger-messages";
import { parse } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const source = (output: string) =>
  parseSource({
    path: "encounter.ts",
    source: `export default { triggers: [{ id: 'Example', outputStrings: { ${output} } }] };`,
  });

describe("reaction message drafts", () => {
  it("extracts every literal message with original translations and variable names", () => {
    const extracted = extractTriggerMessages(
      source("text: { en: '${player}', ko: '${player} 대상' }, other: { en: 'Move', ko: '이동' }"),
    );
    expect(extracted.diagnostics).toEqual([]);
    expect(extracted.messages).toMatchObject([
      {
        key: "Example.text",
        translations: { en: "${player}", ko: "${player} 대상" },
        variables: ["player"],
      },
      { key: "Example.other", variables: [] },
    ]);
    expect(parse(resourceCatalog(extracted.messages, "en"))).toEqual({
      messages: { "Example.text": "{{player}}", "Example.other": "Move" },
    });
  });

  it.each([
    ["text: { en: 'a', ko: 'b' }, ...mustNotExecute()", "mustNotExecute()"],
    ["text: { en: 'a', ko: 'b' }, text: { en: 'c', ko: 'd' }", "text: { en: 'c'"],
    ["[dynamic]: { en: 'a', ko: 'b' }", "[dynamic]"],
    ["text: compute()", "compute()"],
  ])("retains unresolved source for manual review: %s", (output, fragment) => {
    const extracted = extractTriggerMessages(source(output));
    expect(extracted.messages).toEqual([]);
    expect(extracted.diagnostics.length).toBeGreaterThan(0);
    expect(extracted.diagnostics[0]).toMatchObject({ path: "encounter.ts", line: 1 });
    expect(extracted.diagnostics[0]?.original).toContain(fragment);
  });

  it("does not invent missing translations or substitute variables with per-content recipes", () => {
    const extracted = extractTriggerMessages(source("text: { en: '${dir} (Stay)' }"));
    expect(extracted.messages).toMatchObject([
      { key: "Example.text", translations: { en: "${dir} (Stay)" }, variables: ["dir"] },
    ]);
    expect(extracted.diagnostics).toMatchObject([{ reason: "Missing ko text" }]);
    expect(parse(resourceCatalog(extracted.messages, "ko"))).toEqual({ messages: {} });
  });

  it.each(["${player.name}", "${unfinished"])(
    "keeps unresolved interpolation out of catalogs: %s",
    (text) => {
      const extracted = extractTriggerMessages(source(`text: { en: '${text}', ko: '${text}' }`));
      expect(extracted.messages[0]?.translations.en).toBe(text);
      expect(extracted.diagnostics).toHaveLength(2);
      expect(parse(resourceCatalog(extracted.messages, "en"))).toEqual({ messages: {} });
    },
  );

  it("accepts sources with no trigger-local messages", () => {
    expect(
      extractTriggerMessages(parseSource({ path: "empty.ts", source: "export default {};" })),
    ).toEqual({
      messages: [],
      diagnostics: [],
    });
  });
});
