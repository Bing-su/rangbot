import { verifyContent } from "$project/tests/helpers/verify-content";
import { compileContent } from "$src/compiler/compile-content";
import { compileEncounter } from "$src/content/compile-encounter";
import { content } from "$src/engine/content";
import { readCatalogs } from "$src/engine/content-catalog";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

import english from "./en.toml?raw";
import korean from "./ko.toml?raw";
import { readGlobalCatalogs } from "./messages";

vi.setConfig({ testTimeout: 5000 });

const empty = { en: "[messages]", ko: "[messages]" };
const compileCatalogs = (sources: typeof empty) =>
  compileContent(readCatalogs(sources), readGlobalCatalogs()).catalogs;

it.each([
  ["en", "Knockback"],
  ["ko", "넉백"],
])(
  "shares global.knockback between alerts and timeline labels in %s",
  async (language, expected) => {
    const local =
      '[messages]\nwarning="$t(global.knockback)"\n[timeline]\n"--knockback--"="$t(global.knockback)"';
    const catalogs = compileCatalogs({ en: local, ko: local });
    const instance = await content.createI18n(language, catalogs);
    expect(content.translate(instance, "global.knockback").text).toBe(expected);
    expect(content.translate(instance, "warning").text).toBe(expected);
    expect(content.translateTimeline(instance, "--knockback--").text).toBe(expected);
  },
);

it("keeps every extracted global message bilingual with matching interpolation parameters", () => {
  expect(Object.keys(content.readCatalog(english).messages)).toEqual(
    Object.keys(content.readCatalog(korean).messages),
  );
  expect(content.inspectParameters(compileCatalogs(empty))).toEqual([]);
});

it("automatically includes global messages while preserving encounter-local content", async () => {
  const local = { en: '[messages]\nlocal = "Local"\n[names]\nBoss = "Boss"', ko: empty.ko },
    catalogs = compileCatalogs(local),
    instance = await content.createI18n("en", catalogs);
  expect(Object.keys(catalogs.en.messages)).toEqual([
    "local",
    ...Object.keys(content.readCatalog(english).messages).map((key) => `global.${key}`),
  ]);
  expect(catalogs.en).toMatchObject({
    messages: { local: "Local" },
    names: { Boss: "Boss" },
  });
  expect(content.inspectParameters(catalogs)).toEqual([]);
  expect(
    content.translate(instance, "global.tankBusterOnPlayer", {
      language: "ko",
      values: { player: "Tester" },
    }),
  ).toMatchObject({ text: '"Tester" 탱버' });
  expect(local.en).toBe('[messages]\nlocal = "Local"\n[names]\nBoss = "Boss"');
});

const reservedKeys = ["en", "ko"].flatMap((language) =>
  ["messages", "names", "logText", "terms", "timeline"].flatMap((section) =>
    ["global.aoe", "global.custom"].map((key) => [language, section, key] as const),
  ),
);

it.each(reservedKeys)("rejects reserved keys in %s/%s: %s", (language, section, key) => {
  const source = `[messages]\n${section === "messages" ? "" : `[${section}]\n`}${JSON.stringify(key)} = "Local"`;
  expect(() =>
    compileEncounter({ id: "reserved-prefix", zoneId: "123" }, undefined, {
      ...empty,
      [language]: source,
    }),
  ).toThrow(`reserved global prefix: ${language}/${section}/${key}`);
});

it("allows similar local prefixes and bare global keys in all dictionaries", () => {
  const source =
      '[messages]\nglobal = "Local"\nglobalized = "Local"\n[names]\nglobal = "Boss"\nglobalized = "Boss"\n[logText]\nglobal = "Start"\nglobalized = "Start"',
    catalog = compileCatalogs({ en: source, ko: source }).en;
  expect(catalog.messages).toMatchObject({ global: "Local", globalized: "Local" });
  expect(catalog.names).toEqual({ global: "Boss", globalized: "Boss" });
  expect(catalog.logText).toEqual({ global: "Start", globalized: "Start" });
});

it("compiles global keys through the ordinary encounter and catalog validation path", async () => {
  const registration = compileEncounter(
    {
      id: "global-caller",
      zoneId: "123",
      triggers: [
        {
          id: "knockback",
          eventKind: "StartsUsing",
          match: { abilityId: "1234" },
          alert: { messageKey: "global.knockback" },
        },
      ],
    },
    undefined,
    empty,
  );
  expect(await verifyContent.inspect(registration.encounter, registration.catalogs)).toEqual({
    en: [],
    ko: [],
  });
  expect(() => session.create(registration.encounter)).not.toThrow();
  expect(registration.catalogs.ko.messages).toMatchObject({
    "global.knockback": "넉백",
  });
});

it("rejects unknown static global references during compilation", () => {
  expect(() =>
    compileEncounter(
      {
        id: "missing-global",
        zoneId: "123",
        triggers: [
          { id: "missing", eventKind: "StartsUsing", alert: { messageKey: "global.missing" } },
        ],
      },
      undefined,
      empty,
    ),
  ).toThrow("Unknown alert message: missing-global/global.missing");
});

it("shares terms across timeline and alert paths with independent numeric rules", async () => {
  const local = `[timeline]
'20'='$t(global.cast)'
'3'='$t(global.damage)'
[messages]
warning='$t(global.cast) {{player}}'
`,
    catalogs = compileCatalogs({ en: local, ko: local }),
    instance = await content.createI18n("ko", catalogs);
  expect(content.translateTimeline(instance, "20 / 3").text).toBe("(시전) / (피해)");
  expect(content.translate(instance, "warning", { values: { player: "Tester" } }).text).toBe(
    "(시전) Tester",
  );
});
