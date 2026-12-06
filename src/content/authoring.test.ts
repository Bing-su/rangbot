import { sessionSchemas } from "$src/engine/session/session-schema";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import { callout, defineEncounter, onCast } from "./api";
import type { CueAlert, EncounterDefinition, SharedState } from "./authoring";
import { compileEncounter } from "./compile-encounter";

type Rule = NonNullable<EncounterDefinition<SharedState, { tether: "Tether" }>["triggers"]>[number];

vi.setConfig({ testTimeout: 5000 });

it("narrows real author callbacks to the selected log family", () => {
  const definition = {
    id: "typed-events",
    zoneId: "123",
    triggers: [
      onCast("cast", { abilityId: "ABCD" }, callout("cast"), {
        condition: ({ event }) => {
          expectTypeOf(event.castTimeMs).toEqualTypeOf<number>();
          return event.castTimeMs === 1500;
        },
      }),
      {
        id: "action",
        scope: "encounter",
        eventKind: "NetworkAOEAbility",
        condition: ({ event }) => {
          expectTypeOf(event.lineType).toEqualTypeOf<"22">();
          return event.effects[1]?.value === "565D0000";
        },
      },
      {
        id: "movement",
        scope: "encounter",
        eventKind: "ActorMove",
        condition: ({ event }) => {
          expectTypeOf(event.x).toEqualTypeOf<number>();
          return event.moveType === "0014";
        },
      },
    ],
  } satisfies EncounterDefinition;
  const compiled = compileEncounter(definition, 'timeline 2 "Type contracts" {}', {
    en: '[messages]\ncast = "Cast!"',
    ko: '[messages]\ncast = "시전!"',
  });
  expect(sessionSchemas.encounterSchema.parse(compiled.encounter).encounterLogRules).toHaveLength(
    3,
  );
});

// Check author mistakes against the supported API without executing invalid declarations.
export const rejectInvalidAuthoring = (): readonly Rule[] => [
  {
    id: "tether-with-cast-filter",
    eventGroup: "tether",
    // @ts-expect-error Intent: common filters must apply to the group's event family.
    match: { abilityId: "ABCD" },
    events: { Tether: {} },
  },
  {
    id: "cast-marker",
    scope: "encounter",
    eventKind: "StartsUsing",
    // @ts-expect-error Intent: casts cannot match head-marker fields.
    match: { markerId: "00A9" },
  },
  {
    id: "wrong-record",
    scope: "encounter",
    eventKind: "Ability",
    // @ts-expect-error Intent: line 22 belongs to NetworkAOEAbility.
    match: { lineType: "22" },
  },
  {
    id: "movement-control",
    scope: "encounter",
    eventKind: "ActorMove",
    // @ts-expect-error Intent: movement cannot match actor-control parameters.
    match: { param1: "1" },
  },
  {
    id: "numeric-count",
    scope: "encounter",
    eventKind: "GainsEffect",
    // @ts-expect-error Intent: effect count is a hexadecimal parameter, not a numeric stack count.
    match: { count: [1, 2] },
  },
  {
    id: "empty-alternatives",
    scope: "encounter",
    eventKind: "GainsEffect",
    // @ts-expect-error Intent: matcher alternatives must be nonempty.
    match: { effectId: [] },
  },
  {
    id: "misspelled-field",
    scope: "encounter",
    eventKind: "GainsEffect",
    // @ts-expect-error Intent: misspelled fields must not silently weaken matching.
    match: { effectID: "D65" },
  },
  {
    id: "removal-duration",
    scope: "encounter",
    eventKind: "LosesEffect",
    condition: ({ event }) => {
      // @ts-expect-error Intent: removal events do not promise a duration.
      return event.durationMs > 0;
    },
  },
  {
    id: "immutable-observation",
    scope: "encounter",
    eventKind: "GainsEffect",
    condition: ({ event }) => {
      // @ts-expect-error Intent: content must not rewrite observed input.
      event.targetId = "10000001";
      return true;
    },
  },
  {
    id: "async-guard",
    scope: "encounter",
    eventKind: "GainsEffect",
    // @ts-expect-error Intent: guards must return a synchronous decision.
    guard: async () => Promise.resolve(true),
  },
];

// Catch nested mutations and territory/fight lifetime mistakes while content is authored.
export const rejectInvalidStateAccess = (): EncounterDefinition<{
  targets: string[];
  counters: Record<string, number>;
}> => ({
  id: "immutable-fight",
  zoneId: "123",
  initialState: () => ({ targets: [], counters: {} }),
  triggers: [
    {
      id: "nested-state",
      scope: "encounter",
      eventKind: "GainsEffect",
      condition: ({ state }) => {
        // @ts-expect-error Intent: observed arrays are deeply read-only.
        state.targets[0] = "actor";
        // @ts-expect-error Intent: nested records must be changed through a returned transition.
        state.counters.actor = 1;
        return true;
      },
    },
    {
      id: "outside-fight",
      scope: "territory",
      eventKind: "GainsEffect",
      condition: ({ state }) => {
        // @ts-expect-error Intent: territory hooks cannot assume a fight exists.
        return state.targets !== undefined;
      },
      // @ts-expect-error Intent: territory observations cannot replace fight state.
      postRun: () => ({
        state: { targets: [], counters: {} },
      }),
    },
  ],
});

// These declarations exercise the public factory, including callers that omit a satisfies clause.
export function rejectInvalidCueResolvers(): void {
  const cue = { id: "cue", on: { kind: "timelineCue", eventId: "fight/main/cue" } } as const;
  defineEncounter({
    id: "invalid-cue",
    zoneId: "123",
    triggers: [
      {
        ...cue,
        // @ts-expect-error Intent: timeline resolvers must be callable.
        alert: { messageKey: "warning", resolve: "typo" },
      },
    ],
  });
  const wrongState = {
    id: "invalid-cue-state",
    zoneId: "123",
    initialState: () => ({ holder: "Player" }),
    triggers: [
      {
        ...cue,
        alert: {
          messageKey: "warning",
          resolve: (
            _world: Parameters<NonNullable<CueAlert["resolve"]>>[0],
            state: { absent: string } | undefined,
          ) => ({
            messageKey: "warning",
            values: { player: state?.absent ?? "" },
          }),
        },
      },
    ],
  };
  // @ts-expect-error Intent: the resolver must accept the encounter's actual shared state.
  defineEncounter(wrongState);
}
