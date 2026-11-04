import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import type { EncounterDefinition } from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

const sourceId = "positions",
  actorId = "10FF0001",
  definition = {
    id: "position-query",
    zoneId: "123",
    triggers: [
      {
        id: "ask-position",
        scope: "phase",
        eventKind: "gameLog",
        match: { code: "0038", text: "query" },
        request: () => ({ actorIds: [actorId], maxAgeMs: 10, timeoutMs: 1000 }),
        alert: { messageKey: "position" },
        resolve: ({ query }) => ({ outcome: query?.kind ?? "none" }),
      },
    ],
  } satisfies EncounterDefinition,
  timeline = `timeline 1 "Query" {
    start "GameLog" code="0038" line="start"
    phase "first" { enter "GameLog" code="0038" line="start"; }
    phase "second" { enter "GameLog" code="0038" line="next"; }
  }`,
  catalog = '[messages]\nposition = "{{outcome}}"',
  log = (sequence: number, elapsedMs: number, line: string) => ({
    sourceId,
    sequence,
    elapsedMs,
    imported: false,
    kind: "log",
    line: `[12:00:00.000] ${line}`,
  }),
  opening = [
    log(0, 0, "Territory 01:123:Query"),
    log(1, 1, "ChatLog 00:0038::start"),
    log(2, 2, "ChatLog 00:0038::query"),
  ],
  reply = (sequence: number, elapsedMs: number, sampledAtMs: number) => ({
    sourceId,
    sequence,
    elapsedMs,
    kind: "positionQueryResult",
    requestId: "2:0",
    result: { kind: "positions", positions: [{ actorId, sampledAtMs, x: 1, y: 2 }] },
  });

it.each([
  { inputs: [reply(3, 1002, 1001)], outcomes: ["positions"] },
  { inputs: [reply(3, 20, 2)], outcomes: ["stale"] },
  { inputs: [reply(3, 1003, 1003), reply(4, 1004, 1004)], outcomes: ["timeout"] },
  { inputs: [log(3, 50, "ChatLog 00:0038::next"), reply(4, 51, 51)], outcomes: [] },
])("only resumes an owned position query with a valid ordered reply", ({ inputs, outcomes }) => {
  const { encounter } = compileEncounter(definition, timeline, { en: catalog, ko: catalog }),
    { frames } = replay.runOrdered(encounter, sourceId, [...opening, ...inputs]);
  expect(frames[2]?.state.session.positionRequests).toEqual([
    { requestId: "2:0", actorIds: [actorId], maxAgeMs: 10, timeoutMs: 1000 },
  ]);
  expect(
    frames.flatMap(({ state }) => state.session.alerts.map(({ values }) => values?.outcome)),
  ).toEqual(outcomes);
});

it("cannot consume a reply on the frame that first issues the request", () => {
  const delayed = {
      ...definition,
      triggers: definition.triggers.map((rule) => Object.assign({}, rule, { delayMs: 10 })),
    },
    { encounter } = compileEncounter(delayed, timeline, { en: catalog, ko: catalog }),
    { frames } = replay.runOrdered(encounter, sourceId, [
      ...opening,
      reply(3, 20, 20),
      reply(4, 21, 20),
    ]);
  expect(frames[3]?.state.session.positionRequests[0]?.requestId).toBe("2:0");
  expect(frames[3]?.state.session.alerts).toEqual([]);
  expect(frames[4]?.state.session.alerts[0]?.values).toEqual({ outcome: "positions" });
});

it("traces missing evidence and owner cancellation without retaining event payloads", () => {
  const { encounter } = compileEncounter(definition, timeline, { en: catalog, ko: catalog }),
    { frames } = replay.runOrdered(encounter, sourceId, [
      ...opening,
      reply(3, 20, 2),
      log(4, 21, "ChatLog 00:0038::query"),
      log(5, 22, "ChatLog 00:0038::next"),
    ]),
    stale = frames[3]?.state.session.ruleTrace,
    cancelled = frames[5]?.state.session.ruleTrace;
  expect(stale?.[0]).toEqual({
    ruleId: "ask-position",
    ownerId: cancelled?.[0]?.ownerId,
    sequence: 2,
    invocation: 0,
    atMs: 20,
    stage: "query",
    reason: "stale",
  });
  expect(cancelled?.[0]).toMatchObject({
    sequence: 4,
    atMs: 22,
    stage: "cancel",
    reason: "ownerClosed",
  });
});

it("rolls back nested fight state when any output in a batch is invalid", () => {
  type Fight = { counts: { completed: number[] } };
  const batch = {
      id: "position-batch",
      zoneId: "123",
      initialFight: () => ({ counts: { completed: [] } }),
      triggers: [
        {
          id: "batch",
          eventKind: "gameLog",
          match: { code: "0038", text: "query" },
          outputMessages: ["position"],
          postRun: () => ({
            fight: { counts: { completed: [1] } },
            alerts: [
              { id: "valid", messageKey: "position", values: { outcome: "known" } },
              { id: "invalid", messageKey: "position" },
            ],
          }),
        },
      ],
    } satisfies EncounterDefinition<Fight>,
    { encounter } = compileEncounter(batch, timeline, { en: catalog, ko: catalog }),
    { current } = replay.runOrdered(encounter, sourceId, opening);
  expect(current.session).toMatchObject({
    fight: { counts: { completed: [] } },
    alertChanges: [],
    contentFailures: [{ reason: "invalidResult" }],
  });
});

it.each([2001, 2501])(
  "delivers a new loop scope's keyed cue before an equal-time task at %i",
  (at) => {
    const { encounter } = compileEncounter(
        {
          id: "cue-order",
          zoneId: "123",
          triggers: [
            {
              id: "cue",
              on: { kind: "timelineCue", eventId: "pulse" },
              alert: { messageKey: "cue", outputId: "cue" },
            },
            {
              id: "delayed",
              eventKind: "gameLog",
              match: { code: "0038", text: "query" },
              delayMs: 1999,
              alert: { messageKey: "task" },
              outputId: () => "task",
            },
          ],
        },
        `timeline 1 "Loop" {
        start "GameLog" code="0038" line="start"
        phase "active" {
          enter "GameLog" code="0038" line="start"
          loop "repeat" start=1 every=3 count=2 { event "pulse" 1 name="Pulse"; }
        }
      }`,
        { en: '[messages]\ncue = "Cue"\ntask = "Task"', ko: "[messages]" },
      ),
      { current } = replay.runOrdered(encounter, sourceId, [
        ...opening,
        { kind: "tick", sourceId, sequence: 3, elapsedMs: at },
      ]);
    expect(
      current.session.alertChanges.map((change) =>
        change.kind === "upsert" ? change.alert.messageKey : "retract",
      ),
    ).toEqual(["cue", "task"]);
  },
);

it("cancels pre-anchor evidence and requests on a wipe before the fight starts", () => {
  const { encounter } = compileEncounter(
      {
        ...definition,
        collectBeforeStart: true,
        triggers: definition.triggers.map((trigger) =>
          Object.assign({}, trigger, { scope: "fight" }),
        ),
      },
      `timeline 1 "Pre-anchor" {
        start "GameLog" code="0038" line="start"
        wipe "GameLog" code="0038" line="wipe"
      }`,
      { en: catalog, ko: catalog },
    ),
    { frames } = replay.runOrdered(encounter, sourceId, [
      log(0, 0, "Territory 01:123:Query"),
      log(1, 1, "ChatLog 00:0038::query"),
      log(2, 2, "ChatLog 00:0038::wipe"),
      log(3, 3, "ChatLog 00:0038::start"),
    ]);
  expect(frames[1]?.state.session.positionRequests).toHaveLength(1);
  expect(frames[2]?.state.session.logRuleTasks).toEqual([]);
  expect(frames[3]?.state.session.mechanicOwner).not.toBe(frames[1]?.state.session.mechanicOwner);
});

it.each([{ sparse: true }, { sparse: false }])(
  "applies cancellation before later deadlines even when a sparse input closes the phase",
  ({ sparse }) => {
    const scheduling = {
        id: "sparse-post-run",
        zoneId: "123",
        triggers: [
          {
            id: "cancel-next",
            scope: "phase",
            eventKind: "gameLog",
            match: { code: "0038", text: ["a", "b"] },
            delayMs: ({ event }) => (event.text === "a" ? 10 : 20),
            task: { key: ({ event }) => event.text },
            alert: { messageKey: "position" },
            resolve: ({ event }) => ({ outcome: event.text }),
            postRun: ({ event }) => (event.text === "a" ? { cancelTasks: ["b"] } : undefined),
          },
        ],
      } satisfies EncounterDefinition,
      { encounter } = compileEncounter(scheduling, timeline, { en: catalog, ko: catalog }),
      before = [
        ...opening.slice(0, 2),
        log(2, 2, "ChatLog 00:0038::a"),
        log(3, 2, "ChatLog 00:0038::b"),
      ],
      { frames } = replay.runOrdered(
        encounter,
        sourceId,
        sparse
          ? [...before, log(4, 30, "ChatLog 00:0038::next")]
          : [
              ...before,
              { kind: "tick", elapsedMs: 12, sequence: 4, sourceId },
              log(5, 30, "ChatLog 00:0038::next"),
            ],
      );
    expect(
      frames.flatMap(({ state }) => state.session.alerts.map(({ values }) => values?.outcome)),
    ).toEqual(["a"]);
  },
);
