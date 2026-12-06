import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { alertPresentation } from "$src/engine/alert-presentation";
import { session } from "$src/engine/session/session";
import { describe, expect, expectTypeOf, it, vi } from "vite-plus/test";

import type { EncounterDefinition, EncounterTrigger, SharedState } from "./authoring";
import { compileEncounter } from "./compile-encounter";
import { matchTable } from "./match-table";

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

it("rejects an event group whose event kinds declare no handlers", () => {
  const definition: Parameters<typeof compileEncounter>[0] = {
    id: "empty-event-group",
    zoneId: "123",
    triggers: [
      {
        id: "empty",
        eventGroup: "casts",
        events: { StartsUsing: [], StartsUsingExtra: [] },
      },
    ],
  };

  expect(() => compileEncounter(definition, undefined, catalogs)).toThrow(
    "Event group requires at least one handler: empty",
  );
});

it("handles an action once while delivering every target row in input order", () => {
  const caster = { id: "400000AB", name: "Boss" };
  const { encounter } = compileEncounter(
    {
      id: "execution-and-target",
      zoneId: "123",
      triggers: [
        {
          id: "execution",
          eventGroup: "effects",
          events: {
            ActionExecution: {
              match: { abilityId: "A001" },
              alert: { messageKey: "warning" },
              resolve: ({ event }) => ({ observation: event.kind }),
            },
          },
        },
        {
          id: "target",
          eventKind: "ActionEffect",
          match: { abilityId: "A001" },
          alert: { messageKey: "warning" },
          resolve: ({ event }) => ({ observation: event.targetIndex }),
        },
      ],
    } satisfies EncounterDefinition<SharedState, { effects: "ActionExecution" }>,
    undefined,
    catalogs,
  );
  const action = (inputSequence: number, atMs: number, sequence: string, targetIndex?: number) =>
    combatInput.log(
      inputSequence,
      atMs,
      combatInput.action(
        "A001",
        caster,
        targetIndex === undefined
          ? { actionSequence: sequence }
          : { actionSequence: sequence, targetIndex, targetCount: 3 },
      ),
    );
  const run = runEncounter(encounter, [
    zone,
    action(2, 10, "AA", 1),
    action(3, 20, "AB"),
    action(4, 30, "000000aa"),
    action(5, 40, "AA", 2),
    combatInput.log(6, 50, "Territory 01:123:Again"),
    action(7, 60, "AA", 2),
  ]);
  expect(run.alerts.map(({ dueMs, values }) => [dueMs, values?.observation])).toEqual([
    [10, "ActionExecution"],
    [10, 1],
    [20, "ActionExecution"],
    [20, 0],
    [30, 0],
    [40, 2],
    [60, "ActionExecution"],
    [60, 2],
  ]);
  expect(run.failures).toEqual([]);
  expect(() =>
    session.create({
      zoneId: "123",
      encounterLogRules: [
        { id: "invalid-target", on: { eventKind: "ActionExecution", match: { targetIndex: 0 } } },
      ],
    }),
  ).toThrow("Invalid log match field or value");
});

it("opens a clean mechanic round and cancels its earlier work at receipt", () => {
  const collect = { code: "0038", text: "collect" } as const;
  const { encounter } = compileEncounter(
    {
      id: "round-lifetime",
      zoneId: "123",
      triggers: [
        { id: "open", eventKind: "gameLog", match: { code: "0038", text: "open" } },
        { id: "close", eventKind: "gameLog", match: { code: "0038", text: "close" } },
        {
          id: "independent",
          eventKind: "gameLog",
          match: { code: "0038", text: "outside" },
          delayMs: 15,
          alert: { messageKey: "warning" },
        },
        {
          id: "collection",
          eventGroup: "collection",
          round: { startOn: "open", endOn: "close" },
          events: {
            gameLog: [
              {
                match: collect,
                preRun: ({ localState }) => ({ count: Number(localState.count ?? 0) + 1 }),
              },
              {
                match: collect,
                delayMs: 10,
                alert: { messageKey: "warning" },
                resolve: ({ localState }) => ({ count: Number(localState.count ?? 0) }),
              },
            ],
          },
        },
      ],
    } satisfies EncounterDefinition<SharedState, { collection: "gameLog" }>,
    undefined,
    catalogs,
  );
  const run = runEncounter(encounter, [
    zone,
    chat(2, 1, "collect"),
    chat(3, 2, "open"),
    chat(4, 4, "collect"),
    chat(5, 5, "collect"),
    chat(6, 9, "outside"),
    chat(7, 14, "open"),
    combatInput.tick(8, 14),
    chat(9, 16, "collect"),
    combatInput.tick(10, 26),
    chat(11, 27, "collect"),
    chat(12, 30, "close"),
    chat(13, 31, "collect"),
    combatInput.tick(14, 50),
  ]);
  expect(run.alerts.map(({ dueMs, values }) => [dueMs, values?.count])).toEqual([
    [24, undefined],
    [26, 1],
  ]);
  expect(run.failures).toEqual([]);
});

it("admits one named schedule per round while continuing to collect observations", () => {
  const { encounter } = compileEncounter(
    {
      id: "round-scheduler",
      zoneId: "123",
      triggers: [
        { id: "open", eventKind: "gameLog", match: { code: "0038", text: "open" } },
        {
          id: "collection",
          eventGroup: "collection",
          round: { startOn: "open" },
          events: {
            gameLog: [
              {
                match: { code: "0038", text: "collect" },
                preRun: ({ localState }) => ({ count: Number(localState.count ?? 0) + 1 }),
                delayMs: 3,
                task: { key: () => "reminder", oncePerRound: true },
                alert: { messageKey: "warning" },
                resolve: ({ localState }) => ({ count: Number(localState.count) }),
              },
              {
                match: { code: "0038", text: "check" },
                alert: { messageKey: "warning" },
                resolve: ({ localState }) => ({ count: Number(localState.count) }),
              },
            ],
          },
        },
      ],
    } satisfies EncounterDefinition<SharedState, { collection: "gameLog" }>,
    undefined,
    catalogs,
  );
  const run = runEncounter(encounter, [
    zone,
    chat(2, 1, "open"),
    chat(3, 2, "collect"),
    chat(4, 3, "collect"),
    combatInput.tick(5, 5),
    chat(6, 6, "collect"),
    chat(7, 7, "check"),
    combatInput.tick(8, 9),
    chat(9, 10, "open"),
    chat(10, 11, "collect"),
    combatInput.tick(11, 14),
  ]);
  expect(run.alerts.map(({ dueMs, values }) => [dueMs, values?.count])).toEqual([
    [5, 2],
    [7, 3],
    [14, 1],
  ]);
  expect(run.failures).toEqual([]);
});

it("leaves the round schedule available when an immediate task fails", () => {
  const { encounter } = compileEncounter(
    {
      id: "round-scheduler-retry",
      zoneId: "123",
      triggers: [
        { id: "open", eventKind: "gameLog", match: { code: "0038", text: "open" } },
        {
          id: "collection",
          eventGroup: "collection",
          round: { startOn: "open" },
          events: {
            gameLog: {
              match: { code: "0038", text: ["invalid", "valid"] },
              task: { key: () => "reminder", oncePerRound: true },
              alert: { messageKey: "warning" },
              resolve: ({ event }) => ({ count: event.text === "invalid" ? Number.NaN : 1 }),
            },
          },
        },
      ],
    } satisfies EncounterDefinition<SharedState, { collection: "gameLog" }>,
    undefined,
    catalogs,
  );
  const run = runEncounter(encounter, [
    zone,
    chat(2, 1, "open"),
    chat(3, 2, "invalid"),
    chat(4, 3, "valid"),
    chat(5, 4, "valid"),
  ]);
  expect(run.failures).toMatchObject([{ reason: "invalidResult" }]);
  expect(run.alerts.map(({ dueMs, values }) => [dueMs, values?.count])).toEqual([[3, 1]]);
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

        postRun: () => {
          const alert = {
            messageKey: "warning",
            display: false,
            durationMs: 2500,
            speechKey: "warning",
          };
          return { alerts: [owned ? { ...alert, id: "audio" } : alert] };
        },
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

describe.each([
  ["keepPending", "explicit key"],
  ["replacePending", "explicit key"],
  ["keepPending", "scope only"],
  ["replacePending", "scope only"],
] as const)("%s pending work with %s", (policy, partition) => {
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
          task: partition === "scope only" ? { policy } : { key: () => "pending", policy },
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
      { dueMs: policy === "keepPending" ? 11 : count + 10, values: { count } },
      { dueMs: count + 21, values: { count: count + 1 } },
    ]);
    expect(current.contentFailures).toEqual([]);
  });
});

it("replaces an unnamed pending task only within its own instance", () => {
  const { encounter } = compileEncounter(
    {
      id: "instance-pending",
      zoneId: "123",
      triggers: [
        {
          id: "collect",
          eventKind: "gameLog",
          match: { code: "0038", text: ["first", "second"] },
          instance: ({ text }) => text,
          delayMs: 10,
          task: { policy: "replacePending" },
          alert: { messageKey: "warning" },
        },
      ],
    } satisfies EncounterDefinition,
    timeline,
    catalogs,
  );
  const { alerts, failures } = runEncounter(encounter, [
    zone,
    chat(2, 1, "first"),
    chat(3, 2, "second"),
    chat(4, 3, "first"),
    { kind: "tick", sequence: 5, elapsedMs: 13 },
  ]);
  expect(alerts.map(({ dueMs }) => dueMs)).toEqual([12, 13]);
  expect(failures).toEqual([]);
});

it.each([
  ["keepPending", 112],
  ["replacePending", 113],
] as const)("keeps independent work alongside a group task with %s", (policy, managedDueMs) => {
  const actor = { id: "40000001", name: "Boss" };
  const { encounter } = compileEncounter(
    {
      id: "mixed-policy",
      zoneId: "123",
      triggers: [
        {
          id: "mixed",
          eventGroup: "mixed",
          events: {
            gameLog: {
              match: { code: "0038", text: "queue" },
              delayMs: 50,
              alert: { messageKey: "warning" },
            },
            StartsUsing: {
              match: { abilityId: "1000" },
              delayMs: 110,
              task: { policy },
              alert: { messageKey: "warning" },
            },
          },
        },
      ],
    } satisfies EncounterDefinition<SharedState, { mixed: "gameLog" | "StartsUsing" }>,
    undefined,
    catalogs,
  );
  const { alerts, failures } = runEncounter(encounter, [
    zone,
    chat(2, 1, "queue"),
    combatInput.log(3, 2, combatInput.cast("1000", actor)),
    combatInput.log(4, 3, combatInput.cast("1000", actor)),
    chat(5, 4, "queue"),
    combatInput.tick(6, 115),
  ]);
  expect(alerts.map(({ dueMs }) => dueMs)).toEqual([51, 54, managedDueMs]);
  expect(failures).toEqual([]);
});

it("reads a table value after the trigger matcher normalizes the authored ability ID", () => {
  const table = matchTable("abilityId", [["00008c81", "out"]]);
  const { encounter } = compileEncounter(
    {
      id: "table-match",
      zoneId: "123",
      triggers: [
        {
          id: "read-table",
          eventKind: "StartsUsing",
          match: { abilityId: table.keys },
          alert: { messageKey: "warning" },
          resolve: ({ event }) => ({ side: table.get(event.abilityId) ?? "missing" }),
        },
      ],
    } satisfies EncounterDefinition,
    undefined,
    catalogs,
  );
  const { alerts, failures } = runEncounter(encounter, [
    zone,
    combatInput.log(2, 1, combatInput.cast("8C81", { id: "40000001", name: "Boss" })),
  ]);
  expect(alerts.map(({ values }) => values)).toEqual([{ side: "out" }]);
  expect(failures).toEqual([]);
  const mapLocations = matchTable("location", [
    ["0a", "east"],
    ["0b", "west"],
  ]);
  expect(mapLocations.get("0a")).toBe("east");
  expect(mapLocations.get("A")).toBe("east");
  expect(mapLocations.get("000B")).toBe("west");
});

it("normalizes authored and observed head marker IDs in matchTable", () => {
  const markers = matchTable("markerId", [
    ["4f", 1],
    ["0050", 2],
  ]);
  expect(markers.keys).toEqual(["004F", "0050"]);
  expect(markers.get("004F")).toBe(1);
  expect(markers.get("004f")).toBe(1);
  expect(markers.get("4F")).toBe(1);
  expect(markers.get("0051")).toBeUndefined();
});

it("rejects match table keys that become identical after normalization", () => {
  expect(() =>
    matchTable("abilityId", [
      ["A001", "left"],
      ["0000a001", "right"],
    ]),
  ).toThrow("Duplicate abilityId in matchTable: A001");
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
