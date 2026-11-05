import { alertPresentation } from "$src/engine/alert-presentation";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import type { EncounterDefinition } from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

const timeline = `timeline 1 "Trigger contracts" {
    start "GameLog" code="0038" line="start"
    wipe "GameLog" code="0038" line="wipe"
  }`,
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
          outputMessages: ["warning"],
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
              outputMessages: ["warning"],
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
    { current, frames } = replay.run(encounter, [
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
    { current, frames } = replay.run(encounter, [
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
        outputMessages: ["warning"],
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
    { current } = replay.run(encounter, [zone, chat(2, 1, "warn")]),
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
              outputMessages: ["warning"],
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
      { current } = replay.run(encounter, [zone, chat(2, 1, "warn")]);
    expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
    expect(current.alerts).toEqual([]);
    expect([...current.logRuleState.values()]).toEqual([]);
  },
);

it.each([
  { policy: "once" as const, firstDeadline: 11, count: 2 },
  { policy: "replace" as const, firstDeadline: 12, count: 2 },
])(
  "collects every event while $policy controls only pending work",
  ({ policy, firstDeadline, count }) => {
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
      { frames, current } = replay.run(encounter, [
        zone,
        chat(2, 1, "collect"),
        chat(3, 2, "collect"),
        { kind: "tick", sequence: 4, elapsedMs: 12 },
        chat(5, 13, "collect"),
        { kind: "tick", sequence: 6, elapsedMs: 23 },
      ]),
      alerts = frames.flatMap((frame) => frame.alerts);
    expect(alerts.map(({ dueMs, values }) => ({ dueMs, values }))).toEqual([
      { dueMs: firstDeadline, values: { count } },
      { dueMs: 23, values: { count: 3 } },
    ]);
    expect(current.contentFailures).toEqual([]);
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
    { current } = replay.run(encounter, [zone, chat(2, 1, "observe")]);
  expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
  expect(current.sharedState).toEqual({});
  expect([...current.logRuleState.values()]).toEqual([]);
});
