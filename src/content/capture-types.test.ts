import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import type {
  EncounterDefinition,
  EncounterHandler,
  EncounterTrigger,
  EncounterTriggers,
  ResponseDefinition,
} from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

type State = { count: number };
type StructuredCapture = { actor: { id: string; generation: number | null }; counts: number[] };

it("checks explicit captures across continuation hooks and territory scope", () => {
  const rules = [
    {
      id: "structured",
      eventKind: "ActionEffect",
      delayMs: ({ capture }) => {
        expectTypeOf(capture.actor.generation).toEqualTypeOf<number | null>();
        expectTypeOf(capture.counts).toEqualTypeOf<readonly number[]>();
        // @ts-expect-error Captured objects are deeply readonly.
        capture.actor.id = "other";
        // @ts-expect-error Captured arrays cannot be mutated.
        capture.counts[0] = 2;
        // @ts-expect-error Capture keys are checked against this trigger's declaration.
        expect(capture.missing).toBeUndefined();
        return 0;
      },
      capture: ({ state, world, event }) => ({
        actor: { id: event.sourceId, generation: world.actor(event.sourceId).generation ?? null },
        counts: [state.count] as const,
      }),
      guard: ({ capture }) => capture.actor.generation !== null,
      request: ({ capture }) => ({ actorIds: [capture.actor.id], maxAgeMs: 1000, timeoutMs: 100 }),
      task: {
        key: ({ capture }) => capture.actor.id,
        cancelOn: {
          on: { eventKind: "StartsUsing" },
          matches: ({ capture }) => capture.counts.includes(1),
        },
      },
      watch: {
        intervalMs: 100,
        timeoutMs: 1000,
        until: ({ capture }) => capture.counts.length > 0,
        onExpire: ({ capture }) => ({ state: { count: capture.counts.length } }),
      },
      response: {
        evaluate: ({ capture, event }) => {
          expectTypeOf(event.kind).toEqualTypeOf<"Ability" | "NetworkAOEAbility">();
          return { alerts: [{ messageKey: capture.actor.id }] };
        },
      },
      postRun: ({ capture }) => ({ state: { count: capture.counts.length } }),
    } satisfies EncounterTrigger<State, StructuredCapture>,
    {
      id: "territory",
      scope: "territory",
      eventKind: "gameLog",
      match: { code: "0038", text: "observe" },
      capture: ({ state }) => {
        expectTypeOf(state).toEqualTypeOf<undefined>();
        return { label: "warning" };
      },
      alert: { messageKey: "warning" },
      outputId: ({ capture }) => capture.label,
      resolve: ({ capture }) => ({ label: capture.label }),
    } satisfies EncounterTrigger<State, { label: string }>,
    { id: "uncaptured", eventKind: "StartsUsing", alert: { messageKey: "warning" } },
    {
      id: "territory-group",
      scope: "territory",
      eventGroup: "chat",
      events: {
        gameLog: {
          match: { code: "0038", text: "observe" },
          capture: ({ state }) => {
            expectTypeOf(state).toEqualTypeOf<undefined>();
            return { label: "warning" };
          },
          postRun: ({ state, capture }) => {
            expectTypeOf(state).toEqualTypeOf<undefined>();
            return { alerts: [{ messageKey: capture.label }] };
          },
        } satisfies EncounterHandler<undefined, "gameLog", { label: string }>,
      },
    },
  ] satisfies EncounterTriggers<State, { chat: "gameLog" }>;
  expect(rules).toHaveLength(4);
});

it("isolates grouped handlers and executes their captures through the existing engine", () => {
  const definition = {
      id: "explicit-captures",
      zoneId: "123",
      initialState: () => ({ count: 1 }),
      triggers: [
        {
          id: "grouped",
          eventGroup: "observations",
          events: {
            gameLog: {
              match: { code: "0038", text: "observe" },
              capture: () => ({ label: "warning" }),
              delayMs: 10,
              response: {
                evaluate: ({ capture }) => {
                  expectTypeOf(capture.label).toEqualTypeOf<string>();
                  return { alerts: [{ messageKey: capture.label }] };
                },
              },
              postRun: ({ state }) => ({ state: { count: state.count + 1 } }),
            } satisfies EncounterHandler<State, "gameLog", { label: string }>,
            StartsUsing: {
              capture: ({ event }) => ({ end: event.castTimeMs }),
              delayMs: ({ capture }) => {
                // @ts-expect-error Another handler's capture must not leak into this handler.
                expect(capture.label).toBeUndefined();
                return capture.end;
              },
              postRun: ({ capture }) => ({ state: { count: capture.end } }),
            } satisfies EncounterHandler<State, "StartsUsing", { end: number }>,
            ActionEffect: {
              postRun: ({ event }) => {
                expectTypeOf(event.kind).toEqualTypeOf<"Ability" | "NetworkAOEAbility">();
                return undefined;
              },
            },
          },
        },
      ],
    } satisfies EncounterDefinition<
      State,
      { observations: "gameLog" | "StartsUsing" | "ActionEffect" }
    >,
    { encounter } = compileEncounter(definition, undefined, {
      en: '[messages]\nwarning="Warning"',
      ko: '[messages]\nwarning="Warning"',
    }),
    result = runEncounter(encounter, [
      { kind: "zoneSnapshot", elapsedMs: 0, zoneId: "123" },
      { kind: "log", elapsedMs: 1, line: "[12:00:00.000] ChatLog 00:0038::observe" },
      combatInput.log(3, 2, combatInput.cast("1234", { id: "40000001", name: "Boss" })),
      { kind: "tick", elapsedMs: 11 },
      { kind: "tick", elapsedMs: 1502 },
    ]);
  expect(result.failures).toEqual([]);
  expect(result.frames.find((frame) => frame.elapsedMs === 11)?.sharedState).toEqual({ count: 2 });
  expect(result.current.sharedState).toEqual({ count: 1500 });
  expect(result.alerts).toMatchObject([{ messageKey: "warning", dueMs: 11 }]);
});

// These declarations are checked by TypeScript and deliberately never executed.
export const invalidCaptureContracts = (): readonly unknown[] => {
  const wrong = {
    id: "arbitrary-id",
    eventKind: "StartsUsing",
    // @ts-expect-error The declared label must be a string.
    capture: () => ({ label: 1 }),
  } satisfies EncounterTrigger<State, { label: string }>;
  // @ts-expect-error A concrete capture requires a producer.
  const missing = { id: "missing", eventKind: "StartsUsing" } satisfies EncounterTrigger<
    State,
    { label: string }
  >;
  const grouped = {
    match: { code: "0038", text: "observe" },
    // @ts-expect-error A grouped producer must return its own handler's capture.
    capture: () => ({ end: 100 }),
  } satisfies EncounterHandler<State, "gameLog", { label: string }>;
  const optional = {
    id: "optional",
    eventKind: "StartsUsing",
    // @ts-expect-error Optional fields still enforce their value types.
    capture: () => ({ generation: "wrong" }),
  } satisfies EncounterTrigger<State, { generation?: number }>;
  type IndexedCapture = { [key: string]: number; castEnd: number };
  // @ts-expect-error An index signature does not make required captured fields optional.
  const indexed = { id: "indexed", eventKind: "StartsUsing" } satisfies EncounterTrigger<
    State,
    IndexedCapture
  >;
  // @ts-expect-error Group handlers also require producers for indexed captures.
  const indexedHandler = { delayMs: 10 } satisfies EncounterHandler<
    State,
    "StartsUsing",
    IndexedCapture
  >;
  return [wrong, missing, grouped, optional, indexed, indexedHandler];
};

const labelResponse: ResponseDefinition<unknown, State, { label: string }> = {
  evaluate: ({ capture }) => ({ alerts: [{ messageKey: capture.label.toLowerCase() }] }),
};
const catalogs = { en: '[messages]\nwarning="Warning"', ko: '[messages]\nwarning="Warning"' };

// Collections erase captures; compilation must still reject mismatched reusable callbacks.
export const invalidComposedCaptures = (): void => {
  const definition = {
    id: "mismatch",
    zoneId: "123",
    initialState: () => ({ count: 0 }),
    triggers: [
      {
        id: "single",
        eventKind: "StartsUsing",
        capture: () => ({ label: 123 }),
        response: labelResponse,
      },
    ],
  } satisfies EncounterDefinition<State>;
  // @ts-expect-error The response requires a string, but the producer returns a number.
  compileEncounter(definition, undefined, catalogs);
  const group = {
    ...definition,
    triggers: [
      {
        id: "group",
        eventGroup: "casts",
        events: { StartsUsing: { capture: () => ({ label: 123 }), response: labelResponse } },
      },
    ],
  } satisfies EncounterDefinition<State, { casts: "StartsUsing" }>;
  // @ts-expect-error Grouped consumers must match their own producer.
  compileEncounter(group, undefined, catalogs);
  const missing = {
    ...definition,
    triggers: [{ id: "missing", eventKind: "StartsUsing", response: labelResponse }],
  } satisfies EncounterDefinition<State>;
  // @ts-expect-error No producer supplies the response's required label.
  compileEncounter(missing, undefined, catalogs);
  const union = {
    ...definition,
    triggers: [
      {
        id: "union",
        eventKind: "StartsUsing",
        capture: ({ state }) => ({ label: state.count ? "warning" : 123 }),
        response: labelResponse,
      },
    ],
  } satisfies EncounterDefinition<State>;
  // @ts-expect-error Every possible produced value must satisfy the consumer.
  compileEncounter(union, undefined, catalogs);
  const delayed = {
    ...definition,
    triggers: [
      {
        id: "delayed",
        eventKind: "StartsUsing",
        capture: () => ({ castEnd: "wrong" }),
        delayMs: ({ capture }: { capture: { castEnd: number } }) => capture.castEnd,
      },
    ],
  } satisfies EncounterDefinition<State>;
  // @ts-expect-error Reused continuation callbacks also have to match their producer.
  compileEncounter(delayed, undefined, catalogs);
};

it("compiles and executes reusable responses with matching captures", () => {
  const trigger = {
    id: "single",
    eventKind: "StartsUsing",
    capture: () => ({ label: "WARNING" }),
    response: labelResponse,
  } satisfies EncounterTrigger<State, { label: string }>;
  const handler = {
    capture: () => ({ label: "WARNING" }),
    response: labelResponse,
  } satisfies EncounterHandler<State, "StartsUsing", { label: string }>;
  const definition = {
    id: "reused",
    zoneId: "123",
    initialState: () => ({ count: 0 }),
    triggers: [trigger, { id: "group", eventGroup: "casts", events: { StartsUsing: handler } }],
  } satisfies EncounterDefinition<State, { casts: "StartsUsing" }>;
  const { encounter } = compileEncounter(definition, undefined, catalogs);
  const result = runEncounter(encounter, [
    { kind: "zoneSnapshot", elapsedMs: 0, zoneId: "123" },
    combatInput.log(2, 1, combatInput.cast("1234", { id: "40000001", name: "Boss" })),
  ]);
  expect(result.failures).toEqual([]);
  expect(result.alerts.map(({ messageKey }) => messageKey)).toEqual(["warning", "warning"]);
});

it("preserves explicitly declared capture unions", () => {
  type Evidence = { kind: "ready"; point: { x: number } } | { kind: "missing" };
  const rules = [
    {
      id: "evidence",
      eventKind: "StartsUsing",
      capture: ({ state }) =>
        state.count > 0 ? { kind: "ready", point: { x: 100 } } : { kind: "missing" },
      response: {
        evaluate: ({ capture }) => {
          if (capture.kind === "ready") {
            expectTypeOf(capture.point.x).toEqualTypeOf<number>();
          } else {
            expectTypeOf(capture.kind).toEqualTypeOf<"missing">();
          }
          return { alerts: [{ messageKey: "warning" }] };
        },
      },
    } satisfies EncounterTrigger<State, Evidence>,
  ] satisfies EncounterTriggers<State>;
  expect(rules).toHaveLength(1);
});

it("preserves optional-only capture shapes when composing trigger arrays", () => {
  type Captures = { landing: { generation?: number } };
  const landing = {
    id: "reign-landing",
    eventKind: "StartsUsing",
    capture: ({ world, event }) => {
      const generation = world.actor(event.sourceId).generation;
      return generation === undefined ? {} : { generation };
    },
    delayMs: ({ capture }) => {
      expectTypeOf(capture.generation).toEqualTypeOf<number | undefined>();
      return capture.generation ?? 0;
    },
  } satisfies EncounterTrigger<State, Captures["landing"]>;
  const plain = [{ id: "uncaptured", eventKind: "StartsUsing" }] satisfies EncounterTriggers<State>;
  const encounter = {
    id: "composition",
    zoneId: "123",
    initialState: () => ({ count: 0 }),
    triggers: [landing, ...plain],
  } satisfies EncounterDefinition<State>;
  expect(encounter.triggers).toHaveLength(2);
});
