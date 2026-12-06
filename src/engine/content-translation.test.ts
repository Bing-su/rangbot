import { compileEncounter } from "$src/content/compile-encounter";
import { readCatalogs } from "$src/engine/content-catalog";
import { replay } from "$src/engine/replay";
import { translationRules } from "$src/engine/translation-rules";
import { expect, it, vi } from "vite-plus/test";

import { content } from "./content";

vi.setConfig({ testTimeout: 5000 });

it("keeps timeline replacement separate from exact alert IDs and interpolated runtime values", async () => {
  const i18n = await content.createI18n(
    "en",
    readCatalogs({
      en: '[messages]\n"Meteor.*" = "Alert {{player}}"',
      ko: String.raw`[terms]
meteor = '메테오'
'global.cast' = '(시전)'
[timeline]
'Meteor' = '$t(terms.meteor)'
'\(cast\)' = '$t(global.cast)'
[messages]
'Meteor.*' = '$t(terms.meteor): {{player}}'
`,
    }),
  );
  expect(content.translateTimeline(i18n, "Meteor / METEOR (cast)", { language: "ko" })).toEqual({
    kind: "translated",
    language: "ko",
    text: "메테오 / 메테오 (시전)",
  });
  expect(
    content.translate(i18n, "Meteor.*", {
      language: "ko",
      values: { player: "$1 $t(terms.meteor)" },
    }),
  ).toMatchObject({ text: "메테오: $1 $t(terms.meteor)" });
  expect(content.translate(i18n, "Meteor (cast)", { language: "ko" }).kind).toBe("missing");
  expect(content.translateTimeline(i18n, "Untranslated", { language: "ko" })).toMatchObject({
    text: "Untranslated",
    language: "en",
  });
});

it("preserves regex output and alternatives for compiled name conditions", () => {
  const catalog = content.readCatalog(
      "[terms]\ncat='felin(?:e|er|es|en) Nachahmung'\n[names]\n'Copy Cat'=['$t(terms.cat)', '카피 캣']",
    ),
    source = content.namePattern(catalog, "Copy Cat");
  expect(source).toBeDefined();
  const pattern = translationRules.wholePattern(source ?? "");
  for (const candidate of ["feline Nachahmung", "FELINER NACHahmung", "카피 캣"]) {
    expect(pattern.test(candidate)).toBe(true);
  }
  expect(pattern.test("Copy Cat")).toBe(false);
  expect(pattern.test("카피 캣\n")).toBe(false);
});

it("checks parameters introduced by terms in every alert alternative", () => {
  expect(
    content.inspectParameters(
      readCatalogs({
        en: "[terms]\nwarning='Move {{player}}'\n[messages]\nwarning='$t(terms.warning)'",
        ko: "[terms]\nwarning='{{player}} 이동'\n[messages]\nwarning=['$t(terms.warning)', '이동']",
      }),
    ),
  ).toEqual([{ actual: [], alternative: 1, expected: ["player"], key: "warning", locale: "ko" }]);
});

it("accepts numeric rules without relying on declaration order", async () => {
  const i18n = await content.createI18n(
    "ko",
    readCatalogs({
      en: "",
      ko: "timeline = { '20'='스물', '3'='셋' }",
    }),
  );
  expect(content.translateTimeline(i18n, "20 / 3").text).toBe("스물 / 셋");
  const conflicting = content.readCatalog("timeline = { '20'='3', '3'='끝' }");
  expect(content.inspectRules(conflicting, "timeline", ["20"])).not.toEqual([]);
});

it.each(["messages", "timeline"] as const)(
  "%s rendering keeps locale and values specific to each call",
  async (section) => {
    const instance = await content.createI18n(
      "ko",
      readCatalogs({
        en: `[${section}]\nCleave="Cleave {{player}}"`,
        ko: `[${section}]\nCleave="{{player}}: 휩쓸기"`,
      }),
    );
    const render = section === "messages" ? content.translate : content.translateTimeline;
    const cases = [
      {
        language: "ko",
        values: { player: "$1 $t(other)" },
        expected: { kind: "translated", language: "ko", text: "$1 $t(other): 휩쓸기" },
      },
      {
        language: "ko",
        values: { player: "Alice" },
        expected: { kind: "translated", language: "ko", text: "Alice: 휩쓸기" },
      },
      {
        language: "en",
        values: { player: "Bob" },
        expected: { kind: "translated", language: "en", text: "Cleave Bob" },
      },
      {
        language: "ko",
        expected: { kind: "missing", reason: "parameters", parameters: ["player"] },
      },
      {
        language: "ko",
        values: { player: "Carol" },
        expected: { kind: "translated", language: "ko", text: "Carol: 휩쓸기" },
      },
    ];
    for (const { expected, ...options } of cases) {
      expect(render(instance, "Cleave", options)).toMatchObject(expected);
    }
  },
);

it("rejects missing and circular static messages, including unused alternatives", async () => {
  await expect(
    content.createI18n(
      "en",
      readCatalogs({
        en: '[messages]\na=["Valid", "$t(missing)"]',
        ko: "",
      }),
    ),
  ).rejects.toThrow("Missing message reference: en/missing");
  await expect(
    content.createI18n(
      "en",
      readCatalogs({
        en: '[messages]\na="$t(b)"\nb="$t(c)"\nc="$t(a)"',
        ko: "",
      }),
    ),
  ).rejects.toThrow("Circular message reference");
});

it("reports missing dynamic nested keys without exposing interpolated key values", async () => {
  const instance = await content.createI18n(
    "en",
    readCatalogs({
      en: '[messages]\nwarning="$t(choice.{{choice}})"\n"choice.valid"="Valid choice"',
      ko: "",
    }),
  );
  expect(content.translate(instance, "warning", { values: { choice: "private-value" } })).toEqual({
    kind: "missing",
    key: "warning",
    language: "en",
    namespace: "translation",
    reason: "reference",
  });
});

it("keeps shared message analysis isolated from returned arrays and later catalog edits", () => {
  const catalogs = {
    en: content.readCatalog(
      '[messages]\na="$t(choice.{{choice}})"\nb="$t(choice.{{choice}})"\n"choice.one"="{{player}}"',
    ),
    ko: content.readCatalog(""),
  };
  const contract = content.messageContract(catalogs);
  expect(contract.a).toEqual(["choice", "player"]);
  contract.a?.push("callerOnly");
  expect(contract.b).toEqual(["choice", "player"]);
  catalogs.en.messages["choice.two"] = "{{direction}}";
  expect(content.messageContract(catalogs).a).toEqual(["choice", "direction", "player"]);
});

it("validates unused alternatives and cycles after reusing a completed template", () => {
  const catalogs = {
    en: content.readCatalog(
      '[messages]\nwarm="$t(inner)"\nwarning="$t(broken)"\ninner="Valid"\nbroken=["Valid", "$t(missing)"]',
    ),
    ko: content.readCatalog(""),
  };
  expect(() => content.messageContract(catalogs)).toThrow("Missing message reference: en/missing");
  catalogs.en.messages.broken = ["Valid", "$t(broken)"];
  expect(() => content.messageContract(catalogs)).toThrow("Circular message reference");
});

it("rejects a missing Korean reference during compilation even in an unused alternative", () => {
  const catalogs = {
    en: content.readCatalog('[messages]\nwarning="Valid"'),
    ko: content.readCatalog('[messages]\nwarning=["경고", "$t(missing)"]'),
  };
  expect(() => content.messageContract(catalogs)).toThrow("Missing message reference: ko/missing");
});

it.each([
  { catalog: '[terms]\nunused="$t(terms.missing)"', error: /Missing term reference/ },
  { catalog: '[timeline]\n"["="unused"', error: /Invalid regular expression/ },
])("validates unused catalog rules during compilation ($error)", ({ catalog, error }) => {
  const catalogs = {
    en: content.readCatalog('[messages]\nwarning="Valid"'),
    ko: content.readCatalog(catalog),
  };
  expect(() => content.messageContract(catalogs)).toThrow(error);
});

it("rejects dynamic references without any catalog candidate", () => {
  const catalogs = {
    en: content.readCatalog('[messages]\nwarning="$t(misspelled.{{direction}})"'),
    ko: content.readCatalog(""),
  };
  expect(() => content.messageContract(catalogs)).toThrow(
    "Missing message reference: en/misspelled.{{direction}}",
  );
});

it("keeps identical reference templates separate for each resolved locale", () => {
  const catalogs = {
    en: content.readCatalog(`[messages]
      first='$t(inner, {"lng":"en"})'
      second='$t(inner, {"lng":"ko"})'
      inner="{{player}}"
    `),
    ko: content.readCatalog('[messages]\ninner="{{direction}}"'),
  };
  expect(content.messageContract(catalogs)).toMatchObject({
    first: ["player"],
    second: ["direction"],
  });
});

it("passes parameters introduced by reusable terms through the actual alert resolver contract", () => {
  const catalogs = {
      en: '[terms]\nwarning="Move {{player}}"\n[messages]\nwarning="$t(terms.warning)"',
      ko: '[terms]\nwarning="{{player}} 이동"\n[messages]\nwarning="$t(terms.warning)"',
    },
    registration = compileEncounter(
      {
        id: "term-arguments",
        zoneId: "123",
        triggers: [
          {
            id: "cast",
            eventKind: "StartsUsing",
            match: { abilityId: "ABCD" },
            alert: { messageKey: "warning" },
            resolve: () => ({ player: "Alice" }),
          },
        ],
      },
      undefined,
      catalogs,
    ),
    current = replay.run(registration.encounter, [
      { kind: "zoneSnapshot", sequence: 1, elapsedMs: 0, zoneId: "123" },
      {
        kind: "log",
        sequence: 2,
        elapsedMs: 1,
        line: "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Action:E0000000::1:0:0:0:0",
      },
    ]).current;
  expect(current.alerts).toMatchObject([{ messageKey: "warning", values: { player: "Alice" } }]);
  expect(current.contentFailures).toEqual([]);
});

it("tracks nested message locale when deriving parameters rather than treating same-key reuse as a cycle", async () => {
  const sources = {
      en: '[messages]\nwarning=\'$t(warning, {"lng":"ko"})\'',
      ko: '[messages]\nwarning="{{player}} 경고"',
    },
    catalogs = { en: content.readCatalog(sources.en), ko: content.readCatalog(sources.ko) },
    instance = await content.createI18n("en", readCatalogs(sources));
  expect(content.messageParameters(catalogs, "warning")).toEqual(["player"]);
  expect(content.inspectParameters(readCatalogs(sources))).toEqual([]);
  expect(content.translate(instance, "warning", { values: { player: "Alice" } }).text).toBe(
    "Alice 경고",
  );
});

it("uses the runtime nesting syntax for argument derivation and validates nested alternatives", async () => {
  const sources = {
      en: `[messages]\nwarning = "$t(inner, {'lng':'ko'})"`,
      ko: '[messages]\ninner = "{{player}} 경고"',
    },
    catalogs = { en: content.readCatalog(sources.en), ko: content.readCatalog(sources.ko) },
    instance = await content.createI18n("en", readCatalogs(sources));
  expect(content.messageParameters(catalogs, "warning")).toEqual(["player"]);
  expect(content.translate(instance, "warning", { values: { player: "Alice" } }).text).toBe(
    "Alice 경고",
  );
  const invalid = {
    en: content.readCatalog('[messages]\nwarning="$t(inner)"\ninner=["Valid", "$t(missing)"]'),
    ko: content.readCatalog(""),
  };
  expect(() => content.messageParameters(invalid, "warning")).toThrow(
    "Missing message reference: en/missing",
  );
});
