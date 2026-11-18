import { combatInput } from "$project/tests/helpers/combat-input";
import {
  type EncounterDefinition,
  type EncounterHandler,
  type EncounterTrigger,
  type SharedState,
  callout,
} from "$src/content/api";
import { compileEncounter } from "$src/content/compile-encounter";
import { router } from "$src/engine/encounter-router";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

import {
  contentSettingsSchema,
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

it("reads declared option IDs even when their names belong to Object.prototype", () => {
  const settings = contentSettingsSchema.parse({
    titleKey: "title",
    options: [{ id: "__proto__", kind: "boolean", labelKey: "enabled", defaultValue: true }],
  });
  expect(Object.entries(resolveContentOptions("example", settings, {}))).toEqual([
    ["__proto__", true],
  ]);
});
const catalogs = {
  en: '[settings]\ntitle="Example"\nstrategy="Strategy"\nlongDescription="A longer strategy explanation that belongs to content rather than the application renderer."\nnorth="North"\nsouth="South"\nenabled="Enabled"',
  ko: '[settings]\ntitle="예시"\nstrategy="공략"\nlongDescription="공용 렌더러가 아닌 콘텐츠에 속하는 긴 공략 설명입니다."\nnorth="북"\nsouth="남"\nenabled="사용"',
};

const needsNorth = ({ context }: { context?: { options?: { strategy: "north" | "south" } } }) =>
  context?.options?.strategy === "north";

export function checkOptionRequirements(useAllOptions: boolean): void {
  const trigger = {
    id: "requires-enabled",
    eventKind: "StartsUsing",
    condition: ({ context }) => context.options.enabled,
  } satisfies EncounterTrigger<SharedState, SharedState, typeof definition>;
  const encounter = { id: "example", zoneId: "123", triggers: [trigger] };
  compileEncounter({ ...encounter, settings: definition }, undefined, catalogs);
  // @ts-expect-error The encounter must supply the options required by the trigger.
  compileEncounter(encounter, undefined, catalogs);

  const wrongKind = {
    titleKey: "title",
    options: [definition.options[0], { ...definition.options[0], id: "enabled" }],
  } as const;
  const wrongSettings = { ...encounter, settings: wrongKind };
  // @ts-expect-error The trigger expects a boolean, but this declaration supplies a select.
  compileEncounter(wrongSettings, undefined, catalogs);

  const strategyOnly = { ...definition, options: [definition.options[0]] } as const;
  const conditionalSettings = {
    ...encounter,
    settings: useAllOptions ? definition : strategyOnly,
  };
  // @ts-expect-error Every possible settings declaration must supply the required option.
  compileEncounter(conditionalSettings, undefined, catalogs);

  const conditionalEntry = {
    ...encounter,
    settings: {
      ...definition,
      options: [useAllOptions ? definition.options[0] : definition.options[1]],
    },
  } as const;
  // @ts-expect-error An alternative at one tuple position does not guarantee both option IDs.
  compileEncounter(conditionalEntry, undefined, catalogs);

  const group = {
    ...encounter,
    triggers: [
      { id: "group", eventGroup: "casts", condition: needsNorth, events: { StartsUsing: {} } },
    ],
  };
  compileEncounter({ ...group, settings: definition }, undefined, catalogs);
  // @ts-expect-error A group condition also needs its declared option.
  compileEncounter(group, undefined, catalogs);

  const handler = {
    ...group,
    triggers: [
      { id: "group", eventGroup: "casts", events: { StartsUsing: { condition: needsNorth } } },
    ],
  };
  // @ts-expect-error An individual group handler also needs its declared option.
  compileEncounter(handler, undefined, catalogs);
}

const checksEitherOption = ({
  context,
}:
  | { context: { options: { strategy: "north" | "south" } } }
  | {
      context: { options: { enabled: boolean } };
    }) =>
  "strategy" in context.options ? context.options.strategy === "north" : context.options.enabled;

export function checkConditionalHooks(useStrategy: boolean): void {
  const core = { id: "check", eventKind: "StartsUsing" } as const;
  const encounter = { id: "example", zoneId: "123" };
  const conditional = useStrategy ? { ...core, condition: needsNorth } : core;
  // @ts-expect-error The branch with the condition still requires strategy.
  compileEncounter({ ...encounter, triggers: [conditional] }, undefined, catalogs);
  compileEncounter(
    { ...encounter, settings: definition, triggers: [conditional] },
    undefined,
    catalogs,
  );

  const conditionalTriggers = useStrategy
    ? ([{ ...core, condition: needsNorth }] as const)
    : ([core] as const);
  // @ts-expect-error A complete trigger list can also contain an incompatible branch.
  compileEncounter({ ...encounter, triggers: conditionalTriggers }, undefined, catalogs);

  const conditionalEncounter = useStrategy
    ? { ...encounter, settings: definition, triggers: [{ ...core, condition: needsNorth }] }
    : { ...encounter, triggers: [core] };
  compileEncounter(conditionalEncounter, undefined, catalogs);

  const strategyOnly = { ...definition, options: [definition.options[0]] } as const;
  const enabledOnly = { ...definition, options: [definition.options[1]] } as const;
  compileEncounter(
    {
      ...encounter,
      settings: useStrategy ? strategyOnly : enabledOnly,
      triggers: [{ ...core, condition: checksEitherOption }],
    },
    undefined,
    catalogs,
  );
}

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
  expect(session.create(first.encounter).triggerContext.options).toEqual({
    strategy: "south",
    enabled: true,
  });
  const context = { logLanguage: "ko", options: { "first.strategy": "north" } };
  const secondSession = session.create(second.encounter, context);
  expect(secondSession.context).toEqual(context);
  expect(secondSession.triggerContext).toEqual({
    logLanguage: "ko",
    options: { strategy: "south", enabled: true },
  });
  expect(Object.isFrozen(secondSession.triggerContext.options)).toBe(true);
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
  expect(resolveContentOptions("example", settings, { "other.value": "keep" })).toEqual({
    strategy: "south",
    enabled: true,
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

it("uses the original capture and updated options when routed group handlers resume", () => {
  const entries = ["first", "second"].map((id) =>
    compileEncounter(
      {
        id,
        zoneId: "123",
        settings: definition,
        triggers: [
          {
            id: "strategy-callout",
            eventGroup: "strategy",
            condition: ({ context }) => context.options.enabled,
            events: {
              StartsUsing: {
                match: { abilityId: "1234" },
                capture: ({ nowMs, event }) => ({ castEndMs: nowMs + event.castTimeMs }),
                delayMs: ({ capture, nowMs }) => capture.castEndMs - nowMs - 500,
                postRun: ({ context }) => ({
                  alerts: [
                    callout(
                      context.options.strategy === "north" ? "global.spread" : "global.getTowers",
                    ),
                  ],
                }),
              } satisfies EncounterHandler<
                SharedState,
                "StartsUsing",
                { castEndMs: number },
                typeof definition
              >,
            },
          },
        ],
      } satisfies EncounterDefinition<SharedState, { strategy: "StartsUsing" }, typeof definition>,
      undefined,
      catalogs,
    ),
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
  const scheduled = router.step(entered, {
    ...combatInput.log(2, 100, combatInput.cast("1234", { id: "40000001", name: "Test" })),
    imported: false,
    sourceId: "test",
  }).state;
  const updated = router.setContext(scheduled, {
    logLanguage: "ko",
    options: { "first.strategy": "north" },
  });
  expect(updated.sessions.map((entry) => entry.session.triggerContext.options["strategy"])).toEqual(
    ["north", "south"],
  );
  const finished = router.step(updated, {
    ...combatInput.tick(3, 1100),
    sourceId: "test",
  }).state;
  expect(finished.session.alerts).toMatchObject([
    { contentId: "first", messageKey: "global.spread", dueMs: 1100 },
    { contentId: "second", messageKey: "global.getTowers", dueMs: 1100 },
  ]);
  expect(() =>
    router.setContext(entered, { logLanguage: "ko", options: { "second.enabled": "1" } }),
  ).toThrow("Invalid content option");
});
