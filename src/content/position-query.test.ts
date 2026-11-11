import { replay } from "$src/engine/replay";
import type { WatchExpiryContext } from "$src/engine/session/encounter-log-rule";
import { assert, integer, property } from "fast-check";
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
  timeline = `timeline 2 "Query" {
    start "GameLog" code="0038" line="start"
    phase first {
        step main {
            enter "GameLog" code="0038" line="start"
        }
    }
    phase second {
        step main {
            enter "GameLog" code="0038" line="next"
        }
    }
}
`,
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

it.each(["positions", "unavailable", "timeout"] as const)(
  "rechecks guard before postRun when a pending query returns %s",
  (outcome) => {
    const postRun = vi.fn<() => object>(() => ({}));
    const configured = {
      ...definition,
      initialState: () => ({ enabled: true }),
      triggers: [
        {
          id: "ask-position",
          scope: "phase",
          eventKind: "gameLog",
          match: { code: "0038", text: "query" },
          guard: ({ state }) => state.enabled,
          request: () => ({ actorIds: [actorId], maxAgeMs: 10, timeoutMs: 1000 }),
          alert: { messageKey: "position" },
          resolve: ({ query }) => ({ outcome: query?.kind ?? "none" }),
          postRun,
        },
        {
          id: "disable",
          eventKind: "gameLog",
          match: { code: "0038", text: "disable" },
          updateState: () => ({ enabled: false }),
        },
      ],
    } satisfies EncounterDefinition<{ enabled: boolean }>;
    const { encounter } = compileEncounter(configured, timeline, { en: catalog, ko: catalog });
    const input =
      outcome === "timeout"
        ? { kind: "tick", sourceId, sequence: 4, elapsedMs: 1003 }
        : {
            ...reply(4, 4, 4),
            ...(outcome === "unavailable" ? { result: { kind: "unavailable" } } : {}),
          };
    const { frames, current } = replay.runOrdered(encounter, sourceId, [
      ...opening,
      log(3, 3, "ChatLog 00:0038::disable"),
      input,
    ]);
    expect(frames[2]?.state.session.positionRequests).toHaveLength(1);
    expect(current.session.alerts).toEqual([]);
    expect(current.session.positionRequests).toEqual([]);
    expect(current.session.contentFailures).toEqual([]);
    expect(postRun).not.toHaveBeenCalled();
  },
);

it.each([48, 629])("resolves a batch of %i observed actors without a party-size limit", (count) => {
  const actorIds = Array.from({ length: count }, (_, index) =>
      (index + 1).toString(16).padStart(8, "0").toUpperCase(),
    ),
    configured = {
      ...definition,
      triggers: definition.triggers.map((rule) => ({
        ...rule,
        request: () => ({ actorIds, maxAgeMs: 10, timeoutMs: 1000 }),
      })),
    },
    { encounter } = compileEncounter(configured, timeline, { en: catalog, ko: catalog }),
    input = {
      ...reply(3, 3, 3),
      result: {
        kind: "positions",
        positions: actorIds.map((id) => ({ actorId: id, sampledAtMs: 3, x: 1, y: 2 })),
      },
    },
    { current, frames } = replay.runOrdered(encounter, sourceId, [...opening, input]);
  expect(frames[2]?.state.session.positionRequests[0]).toMatchObject({ actorIds });
  expect(current.session.contentFailures).toEqual([]);
  expect(current.session.alerts[0]?.values).toEqual({ outcome: "positions" });
});

it("accepts replies at authored deadlines and expires them one millisecond later", () => {
  assert(
    property(integer({ min: 1, max: 60_000 }), (timeoutMs) => {
      const configured = {
          ...definition,
          triggers: definition.triggers.map((rule) => ({
            ...rule,
            request: () => ({ actorIds: [actorId], maxAgeMs: 10, timeoutMs }),
          })),
        },
        { encounter } = compileEncounter(configured, timeline, { en: catalog, ko: catalog }),
        deadline = 2 + timeoutMs,
        accepted = replay.runOrdered(encounter, sourceId, [
          ...opening,
          reply(3, deadline, deadline),
        ]),
        expired = replay.runOrdered(encounter, sourceId, [
          ...opening,
          reply(3, deadline + 1, deadline + 1),
        ]);
      expect(accepted.frames[2]?.state.session.positionRequests).toMatchObject([{ timeoutMs }]);
      expect(accepted.current.session.alerts[0]?.values).toEqual({ outcome: "positions" });
      expect(expired.current.session.alerts[0]?.values).toEqual({ outcome: "timeout" });
    }),
    { numRuns: 50, examples: [[1], [100], [15_000], [60_000]] },
  );
});

it.each([0, -1, 0.5, Infinity, Number.NaN, Number.MAX_SAFE_INTEGER])(
  "rejects an invalid query timeout of %s without issuing a request",
  (timeoutMs) => {
    const configured = {
        ...definition,
        triggers: definition.triggers.map((rule) => ({
          ...rule,
          request: () => ({ actorIds: [actorId], maxAgeMs: 10, timeoutMs }),
        })),
      },
      { encounter } = compileEncounter(configured, timeline, { en: catalog, ko: catalog }),
      { current } = replay.runOrdered(encounter, sourceId, opening);
    expect(current.session.positionRequests).toEqual([]);
    expect(current.session.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
  },
);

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

it("delivers health from the same ordered snapshot as positions", () => {
  const healthRule = {
      ...definition,
      triggers: definition.triggers.map((rule) =>
        Object.assign({}, rule, {
          resolve: (context: Parameters<typeof rule.resolve>[0]) => {
            const { query } = context,
              health = query?.kind === "positions" ? query.positions[0]?.health : undefined;
            return { outcome: health === undefined ? "unknown" : health.current / health.maximum };
          },
        }),
      ),
    },
    { encounter } = compileEncounter(healthRule, timeline, { en: catalog, ko: catalog }),
    input = {
      ...reply(3, 3, 2),
      result: {
        kind: "positions",
        positions: [{ actorId, sampledAtMs: 2, x: 1, y: 2, health: { current: 0, maximum: 100 } }],
      },
    },
    { current } = replay.runOrdered(encounter, sourceId, [...opening, input]);
  expect(current.session.alerts[0]?.values).toEqual({ outcome: 0 });
});

const healthWatch = {
    ...definition,
    triggers: definition.triggers.map((rule) =>
      Object.assign({}, rule, {
        watch: {
          intervalMs: 100,
          timeoutMs: 1000,
          until: ({ query }: Parameters<typeof rule.resolve>[0]) => {
            const health = query?.kind === "positions" ? query.positions[0]?.health : undefined;
            return health !== undefined && health.current / health.maximum <= 0.85;
          },
        },
      }),
    ),
  } satisfies EncounterDefinition,
  watchReply = (sequence: number, elapsedMs: number, attempt: number, current: number) => ({
    ...reply(sequence, elapsedMs, elapsedMs),
    requestId: `2:0:${attempt}`,
    result: {
      kind: "positions",
      positions: [
        { actorId, sampledAtMs: elapsedMs, x: 1, y: 2, health: { current, maximum: 100 } },
      ],
    },
  }),
  tick = (sequence: number, elapsedMs: number) => ({ sequence, elapsedMs, sourceId, kind: "tick" }),
  distanceReply = (
    sequence: number,
    elapsedMs: number,
    attempt: number,
    distance: number,
    sampledAtMs = elapsedMs,
  ) => ({
    ...reply(sequence, elapsedMs, sampledAtMs),
    requestId: `2:0:${attempt}`,
    result: { kind: "distance", distance, sampledAtMs },
  });

const expiryCatalog = `${catalog}\nexpired="{{last}}/{{at}}"`;
const expiryWatch = {
  ...healthWatch,
  triggers: healthWatch.triggers.map((rule) => ({
    ...rule,
    watch: {
      ...rule.watch,
      onExpire: ({ lastQuery, nowMs }: WatchExpiryContext) => ({
        alerts: [{ messageKey: "expired", values: { last: lastQuery?.kind ?? "none", at: nowMs } }],
      }),
    },
  })),
} satisfies EncounterDefinition;

it.each([1002, 1200])("expires a territory watch without an encounter owner at %s", (at) => {
  const territory = {
    ...expiryWatch,
    triggers: expiryWatch.triggers.map((rule) =>
      Object.assign({}, rule, { scope: "territory" as const }),
    ),
  };
  const { encounter } = compileEncounter(territory, undefined, {
    en: expiryCatalog,
    ko: expiryCatalog,
  });
  const { current } = replay.runOrdered(encounter, sourceId, [...opening, tick(3, at)]);
  expect(current.session.mechanicOwner).toBeUndefined();
  expect(current.session.alerts).toMatchObject([
    { messageKey: "expired", dueMs: 1002, values: { last: "timeout", at: 1002 } },
  ]);
  expect(current.session.logRuleTasks).toEqual([]);
});

it.each(["reset", "sourceLost"])("does not revive a cancelled territory watch after %s", (kind) => {
  const territory = {
    ...expiryWatch,
    triggers: expiryWatch.triggers.map((rule) =>
      Object.assign({}, rule, { scope: "territory" as const }),
    ),
  };
  const { encounter } = compileEncounter(territory, undefined, {
    en: expiryCatalog,
    ko: expiryCatalog,
  });
  const { frames, current } = replay.runOrdered(encounter, sourceId, [
    ...opening,
    { kind, sourceId, sequence: 3, elapsedMs: 1200 },
    tick(4, 1300),
  ]);
  expect(frames.flatMap(({ state }) => state.session.alerts)).toEqual([]);
  expect(current.session.logRuleTasks).toEqual([]);
});

it.each([1002, 1200])("expires once at the total deadline, including sparse input at %s", (at) => {
  const { encounter } = compileEncounter(expiryWatch, timeline, {
    en: expiryCatalog,
    ko: expiryCatalog,
  });
  const { frames, current } = replay.runOrdered(encounter, sourceId, [
    ...opening,
    watchReply(3, 950, 0, 90),
    tick(4, 1001),
    tick(5, at),
    tick(6, at + 1),
  ]);
  expect(frames[3]?.state.session.alerts).toEqual([]);
  expect(frames[4]?.state.session.alerts).toEqual([]);
  expect(frames.flatMap(({ state }) => state.session.alerts)).toMatchObject([
    { messageKey: "expired", dueMs: 1002, values: { last: "positions", at: 1002 } },
  ]);
  expect(current.session.logRuleTasks).toEqual([]);
  expect(frames.flatMap(({ state }) => state.session.contentFailures)).toEqual([]);
});

it("accepts a successful reply at the deadline before a tick closes it", () => {
  const { encounter } = compileEncounter(expiryWatch, timeline, {
    en: expiryCatalog,
    ko: expiryCatalog,
  });
  const { frames } = replay.runOrdered(encounter, sourceId, [
    ...opening,
    watchReply(3, 1002, 0, 80),
    tick(4, 1002),
  ]);
  expect(frames.flatMap(({ state }) => state.session.alerts)).toMatchObject([
    { messageKey: "position", values: { outcome: "positions" } },
  ]);
});

it.each([
  { input: watchReply(3, 1002, 0, 90), last: "positions" },
  {
    input: { ...watchReply(3, 1002, 0, 90), result: { kind: "unavailable" } },
    last: "unavailable",
  },
  { input: tick(3, 1002), last: "timeout" },
])("passes the final $last result to expiry rather than success", ({ input, last }) => {
  const { encounter } = compileEncounter(expiryWatch, timeline, {
    en: expiryCatalog,
    ko: expiryCatalog,
  });
  const { current } = replay.runOrdered(encounter, sourceId, [...opening, input]);
  expect(current.session.alerts).toMatchObject([
    { messageKey: "expired", dueMs: 1002, values: { last, at: 1002 } },
  ]);
  expect(current.session.contentFailures).toEqual([]);
});

it("expires an unissued delayed watch without inventing a last query", () => {
  const delayed = {
    ...expiryWatch,
    triggers: expiryWatch.triggers.map((rule) => ({ ...rule, delayMs: 200 })),
  };
  const { encounter } = compileEncounter(delayed, timeline, {
    en: expiryCatalog,
    ko: expiryCatalog,
  });
  const { current } = replay.runOrdered(encounter, sourceId, [...opening, tick(3, 1500)]);
  expect(current.session.alerts).toMatchObject([
    { messageKey: "expired", dueMs: 1202, values: { last: "none", at: 1202 } },
  ]);
  expect(current.session.positionRequests).toEqual([]);
});

it.each([0, 200])(
  "orders expiry after intervening state changes on a sparse tick (delay %s)",
  (delayMs) => {
    const ordered = {
      id: "ordered-expiry",
      zoneId: "123",
      initialState: () => ({ stage: 0 }),
      triggers: [
        {
          id: "watch",
          eventKind: "gameLog",
          match: { code: "0038", text: "query" },
          delayMs,
          request: () => ({ actorIds: [actorId], maxAgeMs: 10, timeoutMs: 100 }),
          watch: {
            intervalMs: 100,
            timeoutMs: 1000,
            until: () => false,
            onExpire: ({ state }) => ({
              alerts: [{ messageKey: "position", values: { outcome: state.stage } }],
            }),
          },
        },
        {
          id: "advance",
          eventKind: "gameLog",
          match: { code: "0038", text: "query" },
          delayMs: 500,
          postRun: () => ({ state: { stage: 1 } }),
        },
      ],
    } satisfies EncounterDefinition<{ stage: number }>;
    const { encounter } = compileEncounter(ordered, timeline, { en: catalog, ko: catalog });
    const { current } = replay.runOrdered(encounter, sourceId, [...opening, tick(3, 1500)]);
    expect(current.session.alerts).toMatchObject([
      { dueMs: 1002 + delayMs, values: { outcome: 1 } },
    ]);
  },
);

it.each([
  log(3, 1002, "ChatLog 00:0038::next"),
  { sourceId, kind: "reset", sequence: 3, elapsedMs: 1002 },
  { sourceId, kind: "sourceLost", sequence: 3, elapsedMs: 1002 },
])("cancels expiry when its owner closes at the deadline: %j", (end) => {
  const { encounter } = compileEncounter(expiryWatch, timeline, {
    en: expiryCatalog,
    ko: expiryCatalog,
  });
  const { frames, current } = replay.runOrdered(encounter, sourceId, [
    ...opening,
    end,
    tick(4, 1003),
  ]);
  expect(frames.flatMap(({ state }) => state.session.alerts)).toEqual([]);
  expect(current.session.logRuleTasks).toEqual([]);
});

it("reports an invalid expiry decision without running the success alert", () => {
  const invalid = {
    ...expiryWatch,
    triggers: expiryWatch.triggers.map((rule) =>
      Object.assign({}, rule, {
        watch: { ...rule.watch, onExpire: () => ({ alerts: [{ messageKey: "missing" }] }) },
      }),
    ),
  };
  const { encounter } = compileEncounter(invalid, timeline, {
    en: expiryCatalog,
    ko: expiryCatalog,
  });
  const { current } = replay.runOrdered(encounter, sourceId, [...opening, tick(3, 1002)]);
  expect(current.session.alerts).toEqual([]);
  expect(current.session.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
});

it("cancels the replaced watch's expiry and gives its replacement a new budget", () => {
  const keyed = {
    ...expiryWatch,
    triggers: expiryWatch.triggers.map((rule) =>
      Object.assign({}, rule, {
        task: { key: () => "watch", policy: "replace" as const },
      }),
    ),
  };
  const { encounter } = compileEncounter(keyed, timeline, { en: expiryCatalog, ko: expiryCatalog });
  const { frames, current } = replay.runOrdered(encounter, sourceId, [
    ...opening,
    log(3, 502, "ChatLog 00:0038::query"),
    tick(4, 1002),
    tick(5, 1502),
  ]);
  expect(frames[4]?.state.session.alerts).toEqual([]);
  expect(current.session.alerts).toMatchObject([
    { messageKey: "expired", dueMs: 1502, values: { at: 1502 } },
  ]);
  expect(current.session.contentFailures).toEqual([]);
});

it("waits for the HP threshold and ignores a late reply from the previous attempt", () => {
  const { encounter } = compileEncounter(healthWatch, timeline, { en: catalog, ko: catalog }),
    { frames } = replay.runOrdered(encounter, sourceId, [
      ...opening,
      watchReply(3, 3, 0, 90),
      tick(4, 103),
      watchReply(5, 104, 0, 80),
      watchReply(6, 105, 1, 85),
      tick(7, 205),
    ]);
  expect(frames[2]?.state.session.positionRequests[0]?.requestId).toBe("2:0:0");
  expect(frames[4]?.state.session.positionRequests[0]?.requestId).toBe("2:0:1");
  expect(frames.flatMap(({ state }) => state.session.alerts.map(({ dueMs }) => dueMs))).toEqual([
    105,
  ]);
  expect(frames[7]?.state.session.positionRequests).toEqual([]);
});

it.each([
  [log(5, 104, "ChatLog 00:0038::next"), watchReply(6, 105, 1, 80)],
  [tick(5, 1002), watchReply(6, 1003, 1, 80)],
])("ends a watch without an alert on scope closure or timeout", (end, late) => {
  const { encounter } = compileEncounter(healthWatch, timeline, { en: catalog, ko: catalog }),
    { frames, current } = replay.runOrdered(encounter, sourceId, [
      ...opening,
      { ...reply(3, 3, 2), requestId: "2:0:0", result: { kind: "unavailable" } },
      tick(4, 103),
      end,
      late,
    ]);
  expect(frames[4]?.state.session.positionRequests[0]?.requestId).toBe("2:0:1");
  expect(frames.flatMap(({ state }) => state.session.alerts)).toEqual([]);
  expect(current.session.logRuleTasks).toEqual([]);
});

it("only satisfies a named watch with a fresh distance strictly below the threshold", () => {
  const namedWatch = {
      ...definition,
      triggers: [
        {
          ...definition.triggers[0],
          id: "watch-dummy",
          eventKind: "gameLog",
          scope: "phase",
          match: { code: "0038", text: "query" },
          alert: { messageKey: "position" },
          request: () => ({ targetName: "나무인형", maxAgeMs: 100, timeoutMs: 1000 }),
          watch: {
            intervalMs: 1000,
            timeoutMs: 10_000,
            until: ({ query }) => query?.kind === "distance" && query.distance < 5,
          },
        },
      ],
    } satisfies EncounterDefinition,
    { encounter } = compileEncounter(namedWatch, timeline, { en: catalog, ko: catalog }),
    { frames } = replay.runOrdered(encounter, sourceId, [
      ...opening,
      distanceReply(3, 103, 0, 1, 2),
      tick(4, 1103),
      distanceReply(5, 1104, 1, 5),
      tick(6, 2104),
      distanceReply(7, 2105, 2, 4.9),
    ]);
  expect(frames[2]?.state.session.positionRequests).toMatchObject([
    { targetName: "나무인형", requestId: "2:0:0" },
  ]);
  expect(frames.flatMap(({ state }) => state.session.alerts.map(({ dueMs }) => dueMs))).toEqual([
    2105,
  ]);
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
      initialState: () => ({ counts: { completed: [] } }),
      triggers: [
        {
          id: "batch",
          scope: "encounter",
          eventKind: "gameLog",
          match: { code: "0038", text: "query" },

          postRun: () => ({
            state: { counts: { completed: [1] } },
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
    sharedState: { counts: { completed: [] } },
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
              on: { kind: "timelineCue", eventId: "active/main/loop/repeat/pulse" },
              alert: { messageKey: "cue", outputId: "cue" },
            },
            {
              id: "delayed",
              scope: "encounter",
              eventKind: "gameLog",
              match: { code: "0038", text: "query" },
              delayMs: 1999,
              alert: { messageKey: "task" },
              outputId: () => "task",
            },
          ],
        },
        `timeline 2 "Loop" {
    start "GameLog" code="0038" line="start"
    phase active {
        step main {
            enter "GameLog" code="0038" line="start"
            loop repeat start=1 every=3 count=2 {
                event pulse 1 name="Pulse"
            }
        }
    }
}
`,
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

        triggers: definition.triggers.map((trigger) =>
          Object.assign({}, trigger, { scope: "encounter" }),
        ),
      },
      `timeline 2 "Pre-anchor" {
    start "GameLog" code="0038" line="start"
    wipe "GameLog" code="0038" line="wipe"
}
`,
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

it.each([
  { positions: [], outcome: "positions" },
  { positions: [{ actorId, bnpcId: 17327, sampledAtMs: 3, x: 1, y: 2 }], outcome: "positions" },
  { positions: [{ actorId, bnpcId: 17328, sampledAtMs: 3, x: 1, y: 2 }], outcome: "unavailable" },
  { positions: [{ actorId, sampledAtMs: 3, x: 1, y: 2 }], outcome: "unavailable" },
  { positions: [{ actorId, bnpcId: 17327, sampledAtMs: 4, x: 1, y: 2 }], outcome: "stale" },
])("validates discovered NPC samples: $outcome", ({ positions, outcome }) => {
  const rule = definition.triggers[0];
  if (rule === undefined) {
    throw new Error("Missing query rule");
  }
  const configured = {
    ...definition,
    triggers: [
      {
        ...rule,
        request: () => ({ bnpcId: 17327, maxAgeMs: 10, timeoutMs: 1000 }),
      },
    ],
  } satisfies EncounterDefinition;
  const { encounter } = compileEncounter(configured, timeline, { en: catalog, ko: catalog });
  const input = { ...reply(3, 3, 3), result: { kind: "positions", positions } };
  const { current } = replay.runOrdered(encounter, sourceId, [...opening, input]);
  expect(current.session.alerts[0]?.values).toEqual({ outcome });
});
