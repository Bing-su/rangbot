import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { alertPresentation } from "$src/engine/alert-presentation";
import { session } from "$src/engine/session/session";
import { describe, expect, expectTypeOf, it, vi } from "vite-plus/test";

import type { EncounterDefinition, EncounterTrigger } from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

const timeline = `timeline 2 "Trigger contracts" {
    start "GameLog" code="0038" line="start"
    wipe "GameLog" code="0038" line="wipe"
}
`,
  catalogs = { en: '[messages]\nwarning="Warning"', ko: '[messages]\nwarning="Warning"' },
  zone = { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "123" },
  chat = (sequence: number, elapsedMs: number, text: string) => ({
    kind: "log",
    elapsedMs,
    sequence,
    line: `[12:00:00.000] ChatLog 00:0038::${text}`,
  });

it("defaults rules and groups to encounter scope while keeping shared and local state distinct", () => {
  const definition = {
      id: "default-scope",
      zoneId: "123",
      initialState: () => ({ total: 0 }),
      triggers: [
        {
          id: "counter",
          eventKind: "gameLog",
          match: { code: "0038", text: "observe" },
          initialLocalState: () => ({ seen: 0 }),
          preRun: ({ localState }) => ({ seen: Number(localState.seen) + 1 }),
          updateState: ({ state }) => ({ total: state.total + 1 }),

          postRun: ({ state, localState }) => ({
            state: { total: state.total + 10 },
            localState: { seen: Number(localState.seen) + 10 },
            alerts: [
              {
                messageKey: "warning",
                values: { shared: state.total, local: Number(localState.seen) },
              },
            ],
          }),
        },
        {
          id: "group-counter",
          eventGroup: "chat",
          events: {
            gameLog: {
              match: { code: "0038", text: "observe" },
              initialLocalState: () => ({ seen: 100 }),
              preRun: ({ localState }) => ({ seen: Number(localState.seen) + 1 }),

              postRun: ({ state, localState }) => ({
                alerts: [
                  {
                    messageKey: "warning",
                    values: { shared: state.total, local: Number(localState.seen) },
                  },
                ],
              }),
            },
          },
        },
      ],
    } satisfies EncounterDefinition<{ total: number }, { chat: "gameLog" }>,
    { encounter } = compileEncounter(definition, undefined, catalogs),
    { session: current, frames } = runEncounter(encounter, [
      zone,
      chat(2, 1, "observe"),
      chat(3, 2, "observe"),
    ]);
  expect(current.encounter.encounterLogRules.map((rule) => rule.scope)).toEqual([
    "encounter",
    "encounter",
  ]);
  expect(frames.flatMap((frame) => frame.alerts.map((alert) => alert.values))).toEqual([
    { shared: 1, local: 1 },
    { shared: 11, local: 101 },
    { shared: 12, local: 12 },
    { shared: 22, local: 102 },
  ]);
  expect(current.sharedState).toEqual({ total: 22 });
});

it("preserves authored state and captures beyond the former field and text limits", () => {
  const key = "round:" + "x".repeat(64),
    text = "x".repeat(257),
    fields = {
      ...Object.fromEntries(Array.from({ length: 24 }, (_, index) => [String(index), index])),
      [key]: text,
    },
    definition = {
      id: "authored-state",
      zoneId: "123",
      initialState: () => fields,
      triggers: [
        {
          id: "collect",
          eventKind: "gameLog",
          match: { code: "0038", text: "observe" },
          initialLocalState: () => fields,
          updateState: ({ state }) => ({ ...state, collected: true }),
          capture: () => fields,
          delayMs: 1,
          alert: { messageKey: "warning" },
          resolve: ({ capture, localState }) => {
            expect(capture).toEqual(fields);
            expect(localState).toEqual(fields);
            return fields;
          },
          postRun: ({ state, localState }) => ({ state, localState }),
        },
      ],
    } satisfies EncounterDefinition<Record<string, string | number | boolean>>,
    { encounter } = compileEncounter(definition, undefined, catalogs),
    { session: current } = runEncounter(encounter, [
      zone,
      chat(2, 1, "observe"),
      { kind: "tick", sequence: 3, elapsedMs: 2 },
    ]);
  expect(current.contentFailures).toEqual([]);
  expect(current.sharedState).toEqual({ ...fields, collected: true });
  expect(current.alerts[0]?.values).toEqual(fields);
});

it("copies and deeply freezes structured captures before scheduling", () => {
  const point = { x: 1 },
    captured = { actor: { generation: null }, points: [point], ready: true },
    seen: unknown[] = [],
    definition = {
      id: "structured-capture",
      zoneId: "123",
      triggers: [
        {
          id: "snapshot",
          eventKind: "gameLog",
          match: { code: "0038", text: "observe" },
          capture: () => captured,
          delayMs: ({ capture }) => {
            expect(capture).not.toBe(captured);
            expect(Object.isFrozen(capture.actor)).toBe(true);
            expect(Object.isFrozen(capture.points)).toBe(true);
            expect(Array.isArray(capture.points) && Object.isFrozen(capture.points[0])).toBe(true);
            point.x = 9;
            return 1;
          },
          postRun: ({ capture }) => {
            seen.push(capture);
            return { alerts: [{ messageKey: "warning" }] };
          },
        } satisfies EncounterTrigger,
      ],
    } satisfies EncounterDefinition,
    { encounter } = compileEncounter(definition, undefined, catalogs),
    result = runEncounter(encounter, [zone, chat(2, 1, "observe"), { kind: "tick", elapsedMs: 2 }]);
  expect(result.failures).toEqual([]);
  expect(result.alerts).toHaveLength(1);
  expect(seen).toEqual([{ actor: { generation: null }, points: [{ x: 1 }], ready: true }]);
  expect(point.x).toBe(9);
});

it.each([undefined, Number.NaN, Number.POSITIVE_INFINITY, () => 1, new Date(0)])(
  "rejects non-JSON nested captures before committing receipt state: %s",
  (value) => {
    const { encounter } = compileEncounter(
        {
          id: "invalid-capture",
          zoneId: "123",
          initialState: () => ({ count: 0 }),
          triggers: [
            {
              id: "snapshot",
              eventKind: "gameLog",
              match: { code: "0038", text: "observe" },
              updateState: () => ({ count: 1 }),
              capture: () => ({ nested: [value] }),
              alert: { messageKey: "warning" },
            },
          ],
        },
        undefined,
        catalogs,
      ),
      result = runEncounter(encounter, [zone, chat(2, 1, "observe")]);
    expect(result.failures).toMatchObject([{ reason: "invalidResult" }]);
    expect(result.alerts).toEqual([]);
    expect(result.session.sharedState).toEqual({ count: 0 });
    expect(result.session.logRuleTasks).toEqual([]);
  },
);

it("emits and retracts a full alliance of owned alerts in one decision", () => {
  const ids = Array.from({ length: 24 }, (_, index) => `player:${index}`),
    definition = {
      id: "alliance-alerts",
      zoneId: "123",
      triggers: [
        {
          id: "warn-alliance",
          eventKind: "gameLog",
          match: { code: "0038", text: "observe" },

          postRun: () => ({ alerts: ids.map((id) => ({ id, messageKey: "warning" })) }),
        },
        {
          id: "clear-alliance",
          eventKind: "gameLog",
          match: { code: "0038", text: "clear" },
          postRun: () => ({ retract: ids, cancelTasks: ids }),
        },
      ],
    } satisfies EncounterDefinition,
    { encounter } = compileEncounter(definition, undefined, catalogs),
    { frames } = runEncounter(encounter, [zone, chat(2, 1, "observe"), chat(3, 2, "clear")]),
    shown = alertPresentation.apply([], frames[1]?.alertChanges ?? []),
    cleared = alertPresentation.apply(shown.visible, frames[2]?.alertChanges ?? []);
  expect(frames.flatMap((frame) => frame.contentFailures)).toEqual([]);
  expect(shown.visible).toHaveLength(24);
  expect(cleared.visible).toEqual([]);
});

it("keeps territory state across pulls without exposing uninitialized fight data", () => {
  const definition = {
    id: "territory-state",
    zoneId: "123",
    initialState: () => ({ count: 0 }),

    triggers: [
      {
        id: "fight-count",
        scope: "encounter",
        eventKind: "gameLog",
        match: { code: "0038", text: "observe" },
        updateState: ({ state }) => ({ count: state.count + 1 }),
      },
      {
        id: "observe",
        scope: "territory",
        eventGroup: "chat",
        condition: ({ state }) => {
          expectTypeOf(state).toEqualTypeOf<undefined>();
          expect(state).toBeUndefined();
          return true;
        },
        events: {
          gameLog: {
            match: { code: "0038", text: "observe" },
            initialLocalState: () => ({ count: 0 }),
            preRun: ({ localState, state }) => {
              expect(state).toBeUndefined();
              return { count: Number(localState.count) + 1 };
            },
            postRun: ({ localState, state }) => {
              expect(state).toBeUndefined();
              return { localState };
            },
          },
        },
      },
    ],
  } satisfies EncounterDefinition<{ count: number }, { chat: "gameLog" }>;
  const { encounter } = compileEncounter(definition, timeline, catalogs),
    { session: current, frames } = runEncounter(encounter, [
      zone,
      chat(2, 1, "observe"),
      chat(3, 2, "start"),
      chat(4, 3, "observe"),
      chat(5, 4, "wipe"),
      chat(6, 5, "observe"),
      chat(7, 6, "start"),
      chat(8, 7, "observe"),
    ]);
  expect(frames.flatMap((frame) => frame.contentFailures)).toEqual([]);
  expect(
    [...current.logRuleState.values()].find((entry) => entry.ownerId === "territory")?.localState,
  ).toEqual({ count: 4 });
  expect(current.sharedState).toEqual({ count: 2 });
});

it.each([false, true])("delivers dynamic audio-only alerts with owned=%s", (owned) => {
  const definition = {
    id: "dynamic-audio",
    zoneId: "123",

    triggers: [
      {
        id: "audio",
        scope: "encounter",
        eventKind: "gameLog",
        match: { code: "0038", text: "warn" },

        postRun: () => ({
          alerts: [
            {
              ...(owned ? { id: "audio" } : {}),
              messageKey: "warning",
              display: false,
              durationMs: 2500,
              speechKey: "warning",
            },
          ],
        }),
      },
    ],
  } satisfies EncounterDefinition;
  const { encounter } = compileEncounter(definition, timeline, catalogs),
    { session: current } = runEncounter(encounter, [zone, chat(2, 1, "warn")]),
    presented = alertPresentation.apply([], current.alertChanges),
    announcements = [...current.alerts, ...presented.announce];
  expect(current.contentFailures).toEqual([]);
  expect(presented.visible).toEqual([]);
  expect(announcements).toMatchObject([{ display: false, durationMs: 2500, speechKey: "warning" }]);
});

it.each([{ display: false }, { durationMs: 0 }])(
  "rejects invalid dynamic alert settings %j atomically",
  (options) => {
    const { encounter } = compileEncounter(
        {
          id: "invalid-alert",
          zoneId: "123",

          triggers: [
            {
              id: "invalid",
              scope: "encounter",
              eventKind: "gameLog",
              match: { code: "0038", text: "warn" },

              postRun: () => ({
                localState: { committed: 1 },
                alerts: [{ messageKey: "warning", ...options }],
              }),
            },
          ],
        },
        timeline,
        catalogs,
      ),
      { session: current } = runEncounter(encounter, [zone, chat(2, 1, "warn")]);
    expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
    expect(current.alerts).toEqual([]);
    expect([...current.logRuleState.values()]).toEqual([]);
  },
);

it("rejects missing parameters in dynamic nested branches before committing a decision", () => {
  const messages =
      '[messages]\nwarning="$t(target.{{target}})"\n"target.self"="You"\n"target.other"="{{player}}"',
    { encounter } = compileEncounter(
      {
        id: "nested-contract",
        zoneId: "123",
        initialState: () => ({ committed: false }),
        triggers: [
          {
            id: "warn",
            eventKind: "gameLog",
            match: { code: "0038", text: "warn" },
            postRun: () => ({
              state: { committed: true },
              alerts: [{ messageKey: "warning", values: { target: "other" } }],
            }),
          },
        ],
      },
      timeline,
      { en: messages, ko: messages },
    ),
    { session: current } = runEncounter(encounter, [zone, chat(2, 1, "warn")]);
  expect(current.encounter.messageContract.warning).toEqual(["player", "target"]);
  expect(current.sharedState).toEqual({ committed: false });
  expect(current.alerts).toEqual([]);
  expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
});

describe.each(["once", "replace"] as const)("%s pending work", (policy) => {
  // Exhaust the small input space so every burst size runs once for each policy.
  it.each([1, 2, 3, 4, 5, 6, 7, 8])("collects all %i events and rearms after delivery", (count) => {
    const definition = {
      id: "pending-policy",
      zoneId: "123",

      triggers: [
        {
          id: "collect",
          scope: "encounter",
          eventKind: "gameLog",
          match: { code: "0038", text: "collect" },
          initialLocalState: () => ({ count: 0 }),
          preRun: ({ localState }) => ({ count: Number(localState.count) + 1 }),
          delayMs: 10,
          task: { key: () => "pending", policy },
          alert: { messageKey: "warning" },
          resolve: ({ localState }) => localState,
        },
      ],
    } satisfies EncounterDefinition;
    const { encounter } = compileEncounter(definition, timeline, catalogs),
      { alerts, session: current } = runEncounter(encounter, [
        zone,
        ...Array.from({ length: count }, (_, index) => chat(index + 2, index + 1, "collect")),
        { kind: "tick", sequence: count + 2, elapsedMs: count + 10 },
        chat(count + 3, count + 11, "collect"),
        { kind: "tick", sequence: count + 4, elapsedMs: count + 21 },
      ]);
    expect(alerts.map(({ dueMs, values }) => ({ dueMs, values }))).toEqual([
      { dueMs: policy === "once" ? 11 : count + 10, values: { count } },
      { dueMs: count + 21, values: { count: count + 1 } },
    ]);
    expect(current.contentFailures).toEqual([]);
  });
});

it.each([-1, 0.5, Number.NaN, Infinity, Number.MAX_SAFE_INTEGER])(
  "rejects a dynamic delay of %s without committing pre-run changes",
  (delayMs) => {
    const { encounter } = compileEncounter(
        {
          id: "invalid-delay",
          zoneId: "123",
          initialState: () => ({ count: 0 }),
          triggers: [
            {
              id: "observe",
              eventKind: "gameLog",
              match: { code: "0038", text: "observe" },
              initialLocalState: () => ({ count: 0 }),
              preRun: () => ({ count: 1 }),
              updateState: () => ({ count: 1 }),
              delayMs: () => delayMs,
              alert: { messageKey: "warning" },
            },
          ],
        } satisfies EncounterDefinition<{ count: number }>,
        undefined,
        catalogs,
      ),
      { session: current } = runEncounter(encounter, [zone, chat(2, 1, "observe")]);
    expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
    expect(current.sharedState).toEqual({ count: 0 });
    expect([...current.logRuleState.values()]).toEqual([]);
    expect(current.logRuleTasks).toEqual([]);
    expect(current.alerts).toEqual([]);
  },
);

it.each(["invalid", "exception"] as const)(
  "isolates an %s initial state while the timeline runs",
  (failure) => {
    const { encounter } = compileEncounter(
        {
          id: "invalid-initial-state",
          zoneId: "123",
          initialState: () => {
            if (failure === "exception") {
              throw new Error("Initializer failed");
            }
            return { count: Number.NaN };
          },
          triggers: [
            {
              id: "observe",
              eventKind: "gameLog",
              match: { code: "0038", text: "observe" },
              alert: { messageKey: "warning" },
            },
          ],
        } satisfies EncounterDefinition<{ count: number }>,
        timeline,
        catalogs,
      ),
      { session: current, frames } = runEncounter(encounter, [
        zone,
        chat(2, 1, "start"),
        chat(3, 2, "observe"),
      ]);
    expect(frames.flatMap((frame) => frame.contentFailures)).toContainEqual({
      hook: "initialState",
      messageKey: "initialState",
      reason: failure === "invalid" ? "invalidResult" : "exception",
    });
    expect(current.sharedState).toBeUndefined();
    expect(current.alerts).toEqual([]);
    expect(current.structured?.frame.running).toBe(true);
  },
);

it("rejects territory fight updates at the runtime boundary", () => {
  expect(() =>
    session.create({
      zoneId: "123",
      timeline,
      initialState: () => ({ count: 0 }),
      encounterLogRules: [
        {
          id: "invalid",
          scope: "territory",
          on: { eventKind: "GainsEffect" },
          updateState: () => ({ count: 1 }),
        },
      ],
    }),
  ).toThrow(/Territory rules/);
});

it("rejects a territory post-run fight replacement without committing its state", () => {
  const { encounter } = compileEncounter(
      {
        id: "invalid-territory-transition",
        zoneId: "123",

        initialState: () => ({ count: 0 }),
        triggers: [
          {
            id: "observe",
            scope: "territory",
            eventKind: "gameLog",
            match: { code: "0038", text: "observe" },
            postRun: () => ({ localState: { count: 1 }, state: { count: 99 } }),
          },
        ],
      },
      timeline,
      catalogs,
    ),
    { session: current } = runEncounter(encounter, [zone, chat(2, 1, "observe")]);
  expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
  expect(current.sharedState).toEqual({});
  expect([...current.logRuleState.values()]).toEqual([]);
});
