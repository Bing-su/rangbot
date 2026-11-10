import { compileEncounter } from "$src/content/compile-encounter";
import { router } from "$src/engine/encounter-router";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

import {
  contentSettingsSchema,
  createContentOptionsReader,
  optionStorageKey,
  optionValue,
  resolveContentOptions,
} from "./content-options";

vi.setConfig({ testTimeout: 5000 });
const definition = {
  titleKey: "title",
  options: [
    {
      id: "strategy",
      kind: "select",
      labelKey: "strategy",
      descriptionKey: "longDescription",
      defaultValue: "south",
      choices: [
        { value: "north", labelKey: "north" },
        { value: "south", labelKey: "south" },
      ],
    },
    { id: "enabled", kind: "boolean", labelKey: "enabled", defaultValue: true },
  ],
} as const;

it("reads declared domain values without exposing storage keys or boolean strings", () => {
  const read = createContentOptionsReader("example", definition);
  expect(read({})).toEqual({ strategy: "south", enabled: true });
  expect(
    read({ "example.strategy": "north", "example.enabled": "false", unrelated: "kept" }),
  ).toEqual({ strategy: "north", enabled: false });
  expect(() => read({ "example.strategy": "invalid" })).toThrow("Invalid content option");
  expect(() => read({ "example.enabled": "yes" })).toThrow("Invalid content option");
});

it("reads declared option IDs even when their names belong to Object.prototype", () => {
  const read = createContentOptionsReader("example", {
    titleKey: "title",
    options: [{ id: "__proto__", kind: "boolean", labelKey: "enabled", defaultValue: true }],
  });
  expect(Object.entries(read({}))).toEqual([["__proto__", true]]);
});
const catalogs = {
  en: '[settings]\ntitle="Example"\nstrategy="Strategy"\nlongDescription="A longer strategy explanation that belongs to content rather than the application renderer."\nnorth="North"\nsouth="South"\nenabled="Enabled"',
  ko: '[settings]\ntitle="예시"\nstrategy="공략"\nlongDescription="공용 렌더러가 아닌 콘텐츠에 속하는 긴 공략 설명입니다."\nnorth="북"\nsouth="남"\nenabled="사용"',
};

it("compiles ungrouped content with non-none defaults and isolates identical option IDs", () => {
  const first = compileEncounter(
    { id: "first", zoneId: "123", settings: definition },
    undefined,
    catalogs,
  );
  const second = compileEncounter(
    { id: "second", zoneId: "124", settings: definition },
    undefined,
    catalogs,
  );
  expect(first.settings?.groups).toEqual([]);
  expect(session.create(first.encounter).context.options).toEqual({
    "first.strategy": "south",
    "first.enabled": "true",
  });
  expect(
    session.create(second.encounter, { logLanguage: "ko", options: { "first.strategy": "north" } })
      .context.options,
  ).toEqual({ "first.strategy": "north", "second.strategy": "south", "second.enabled": "true" });
});

it("rejects malformed defaults, duplicates, missing groups, missing translations and long storage keys", () => {
  const select = definition.options[0];
  expect(
    contentSettingsSchema.safeParse({
      ...definition,
      options: [{ ...select, defaultValue: "missing" }],
    }).success,
  ).toBe(false);
  expect(
    contentSettingsSchema.safeParse({ ...definition, options: [select, select] }).success,
  ).toBe(false);
  expect(
    contentSettingsSchema.safeParse({ ...definition, options: [{ ...select, groupId: "missing" }] })
      .success,
  ).toBe(false);
  expect(
    contentSettingsSchema.safeParse({
      ...definition,
      options: [{ ...select, choices: [select.choices[0], select.choices[0]] }],
    }).success,
  ).toBe(false);
  expect(() =>
    compileEncounter({ id: "example", zoneId: "123", settings: definition }, undefined, {
      en: "",
      ko: "",
    }),
  ).toThrow("Missing content settings text");
  expect(() => optionStorageKey("a".repeat(60), "strategy")).toThrow("Too big");
});

it("keeps absent values distinct from malformed values and serializes boolean values exactly", () => {
  const settings = contentSettingsSchema.parse(definition);
  expect(resolveContentOptions("example", settings, { "other.value": "keep" })).toMatchObject({
    "other.value": "keep",
    "example.enabled": "true",
  });
  expect(() =>
    resolveContentOptions("example", settings, { "example.strategy": "missing" }),
  ).toThrow("Invalid content option");
  expect(() => resolveContentOptions("example", settings, { "example.enabled": "1" })).toThrow(
    "Invalid content option",
  );
  const boolean = settings.options.find((option) => option.kind === "boolean");
  if (boolean === undefined) {
    throw new Error("Missing boolean fixture");
  }
  expect(optionValue(boolean, "false")).toBe("false");
});

it("resolves defaults independently in routed content on entry and context changes", () => {
  const entries = ["first", "second"].map((id) =>
    compileEncounter({ id, zoneId: "123", settings: definition }, undefined, catalogs),
  );
  const prepared = entries.map((entry) => ({ id: entry.id, encounter: entry.encounter }));
  const initial = router.create(prepared, "test");
  const entered = router.step(initial, {
    kind: "zoneSnapshot",
    sourceId: "test",
    sequence: 1,
    elapsedMs: 0,
    zoneId: "123",
  }).state;
  const updated = router.setContext(entered, {
    logLanguage: "ko",
    options: { "first.strategy": "north" },
  });
  expect(
    updated.sessions.map((entry) => entry.session.context.options[`${entry.id}.strategy`]),
  ).toEqual(["north", "south"]);
  expect(() =>
    router.setContext(entered, { logLanguage: "ko", options: { "second.enabled": "1" } }),
  ).toThrow("Invalid content option");
});
