import { alertPresentation } from "$src/engine/alert-presentation";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { assert, constantFrom, integer, property } from "fast-check";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import type { EncounterDefinition, ResponseDefinition } from "./authoring";
import { compileEncounter } from "./compile-encounter";
import { responses } from "./global/responses";

vi.setConfig({ testTimeout: 5000 });

const catalogs = {
    en: '[messages]\nwarning="Warning"\nspoken="Move {{player}}"',
    ko: '[messages]\nwarning="경고"\nspoken="{{player}} 이동"',
  },
  zone = { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "123" },
  chat = (sequence: number, elapsedMs: number, text = "warn") => ({
    kind: "log",
    elapsedMs,
    sequence,
    line: `[12:00:00.000] ChatLog 00:0038::${text}`,
  }),
  watchReply = (sequence: number, elapsedMs: number, attempt: number, x: number) => ({
    kind: "positionQueryResult",
    sequence,
    elapsedMs,
    requestId: `2:0:${attempt}`,
    result: {
      kind: "positions",
      positions: [{ actorId: "10000001", sampledAtMs: elapsedMs, x, y: 0 }],
    },
  }),
  compile = (options: Record<string, unknown>, sources = catalogs) =>
    compileEncounter(
      {
        id: "responses",
        zoneId: "123",
        initialState: () => ({ count: 0 }),
        triggers: [
          {
            id: "warning",
            eventKind: "gameLog",
            match: { code: "0038", text: "warn" },
            ...options,
          },
        ],
      },
      'timeline 1 "Responses" { start "GameLog" code="0038" line="warn"; wipe "GameLog" code="0038" line="wipe"; }',
      sources,
    ).encounter,
  fail = () => {
    throw new Error("Callback failure");
  },
  warning: ResponseDefinition = {
    outputMessages: ["warning"],
    evaluate: () => ({ alerts: [{ messageKey: "warning" }] }),
  };

it("binds response and explicit dependencies without evaluating during compilation", () => {
  const evaluate = vi.fn<ResponseDefinition["evaluate"]>(() => ({
      alerts: [{ messageKey: "warning", speechKey: "spoken", values: { player: "Player" } }],
    })),
    encounter = compile({
      response: { outputMessages: ["warning", "spoken"], evaluate },
      outputMessages: ["warning"],
    });
  expect(evaluate).not.toHaveBeenCalled();
  expect(session.create(encounter).encounter.encounterLogRules[0]?.outputMessages).toEqual({
    warning: [],
    spoken: ["player"],
  });
  const { current } = replay.run(encounter, [zone, chat(2, 1)]);
  expect(evaluate).toHaveBeenCalledTimes(1);
  expect(current.contentFailures).toEqual([]);
  expect(current.alerts).toMatchObject([{ messageKey: "warning", speechKey: "spoken" }]);
});

it.each(["alert", "resolve", "outputId"])("rejects response combined with %s", (field) => {
  expect(() => compile({ response: warning, [field]: {} })).toThrow("cannot be combined");
});

it("validates required parameters when a shared factory overrides its speech key", () => {
  const encounter = compile({ response: responses.aoe({ speechKey: "spoken" }) }),
    { current } = replay.run(encounter, [zone, chat(2, 1)]);
  expect(current.encounter.encounterLogRules[0]?.outputMessages).toEqual({
    "global.aoe": [],
    spoken: ["player"],
  });
  expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
  expect(current.alerts).toEqual([]);
});

it.each([
  { outputMessages: ["missing"], evaluate: () => ({}) },
  { outputMessages: ["warning"], evaluate: "callback" },
])("rejects invalid response declarations %j", (response) => {
  expect(() => compile({ response })).toThrow(/Missing response message|Invalid input/);
});

it.each(["response", "trigger"])("resolves long message keys declared by the %s", (owner) => {
  const key = "k".repeat(65),
    source = `[messages]\nwarning="Warning"\n${key}="Warning"`;
  const encounter = compile(
      {
        response: {
          outputMessages: owner === "response" ? [key] : ["warning"],
          evaluate: () => ({ alerts: [{ messageKey: key }] }),
        },
        outputMessages: owner === "trigger" ? [key] : [],
      },
      { en: source, ko: source },
    ),
    { current } = replay.run(encounter, [zone, chat(2, 1)]);
  expect(current.alerts).toMatchObject([{ messageKey: key }]);
  expect(current.contentFailures).toEqual([]);
});

it.each([
  { alerts: [{ messageKey: "spoken" }] },
  { alerts: [{ messageKey: "warning", speechKey: "spoken" }] },
  { alerts: [{ messageKey: "undeclared" }] },
  { alerts: [{ messageKey: "warning", values: { value: Infinity } }] },
  { alerts: [{ messageKey: "warning", values: { "": "empty key" } }] },
  { state: { count: 99 } },
  { alerts: [{ messageKey: "warning", durationMs: 0 }] },
  {
    alerts: [
      { id: "same", messageKey: "warning" },
      { id: "same", messageKey: "warning" },
    ],
  },
])("rejects invalid response selection %j without committing completion state", (selection) => {
  const { current } = replay.run(
    compile({
      response: { outputMessages: ["warning", "spoken"], evaluate: () => selection },
      postRun: () => ({ state: { count: 1 } }),
    }),
    [zone, chat(2, 1)],
  );
  expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
  expect(current.alerts).toEqual([]);
  expect(current.sharedState).toEqual({ count: 0 });
});

it.each([
  { alerts: [{ messageKey: "warning" }] },
  { localState: { invalid: true } },
  { localState: { invalid: Infinity } },
  null,
])("rejects invalid completion %j without delivering the selected alert", (completion) => {
  const { current } = replay.run(compile({ response: warning, postRun: () => completion }), [
    zone,
    chat(2, 1),
  ]);
  expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
  expect(current.alerts).toEqual([]);
});

it.each(["response", "completion"])("reports a %s exception without partial output", (stage) => {
  const { current } = replay.run(
    compile({
      response: stage === "response" ? { ...warning, evaluate: fail } : warning,
      postRun: stage === "completion" ? fail : undefined,
    }),
    [zone, chat(2, 1)],
  );
  expect(current.contentFailures).toMatchObject([{ reason: "exception" }]);
  expect(current.alerts).toEqual([]);
});

it("evaluates once at the deadline with current evidence and original capture", () => {
  const calls: string[] = [],
    response: ResponseDefinition = {
      outputMessages: ["spoken"],
      evaluate: ({ world, capture }) => {
        calls.push("response");
        return {
          alerts: [
            {
              messageKey: "spoken",
              values: {
                player: world.primaryPlayer()?.id ?? "unknown",
                captured: Number(capture.value),
              },
            },
          ],
        };
      },
    },
    { frames, current } = replay.run(
      compile({
        response,
        capture: () => ({ value: 7 }),
        delayMs: 10,
        postRun: () => {
          calls.push("completion");
          return { state: { count: 1 } };
        },
      }),
      [
        zone,
        chat(2, 1),
        {
          kind: "log",
          sequence: 3,
          elapsedMs: 5,
          line: "[12:00:00.000] ChangePrimaryPlayer 02:10FF0001:Player",
        },
        { kind: "tick", sequence: 4, elapsedMs: 11 },
      ],
    );
  expect(frames[1]?.alerts).toEqual([]);
  expect(calls).toEqual(["response", "completion"]);
  expect(current.alerts).toMatchObject([
    { dueMs: 11, values: { player: "10FF0001", captured: 7 } },
  ]);
  expect(current.sharedState).toEqual({ count: 1 });
});

it.each(["sourceLost", "reset", "zone", "wipe"])("cancels delayed responses on %s", (kind) => {
  const evaluate = vi.fn<ResponseDefinition["evaluate"]>(warning.evaluate);
  let invalidation: unknown = { kind, elapsedMs: 5, sequence: 3 };
  if (kind === "zone") {
    invalidation = {
      kind: "log",
      elapsedMs: 5,
      sequence: 3,
      line: "[12:00:00.000] Territory 01:456:Other",
    };
  }
  if (kind === "wipe") {
    invalidation = chat(3, 5, "wipe");
  }
  const { current } = replay.run(compile({ response: { ...warning, evaluate }, delayMs: 10 }), [
    zone,
    chat(2, 1),
    invalidation,
    { kind: "tick", sequence: 4, elapsedMs: 11 },
  ]);
  expect(evaluate).not.toHaveBeenCalled();
  expect(current.alerts).toEqual([]);
});

it("preserves the order of generated response batches, including empty and alliance-sized outputs", () => {
  assert(
    property(integer({ min: 0, max: 48 }), (count) => {
      const { current } = replay.run(
        compile({
          response: {
            ...warning,
            evaluate: () => ({
              alerts: Array.from({ length: count }, (_, index) => ({
                messageKey: "warning",
                values: { index },
              })),
              diagnostic: "insufficientEvidence",
            }),
          },
        }),
        [zone, chat(2, 1)],
      );
      expect(current.alerts.map((alert) => alert.values)).toEqual(
        Array.from({ length: count }, (_, index) => ({ index })),
      );
      expect(current.contentFailures).toEqual([]);
      expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
    }),
    { numRuns: 50, examples: [[0], [1], [2], [24], [48]] },
  );
});

it("rejects an invalid alert anywhere in a response batch without committing valid siblings or completion state", () => {
  assert(
    property(
      integer({ min: 0, max: 24 }),
      integer({ min: 0, max: 24 }),
      constantFrom("message", "duration"),
      (count, slot, invalidKind) => {
        const valid = Array.from({ length: count }, (_, index) => ({
            id: `player:${index}`,
            messageKey: "warning",
          })),
          invalid =
            invalidKind === "message"
              ? { id: "invalid", messageKey: "undeclared" }
              : { id: "invalid", messageKey: "warning", durationMs: 0 },
          index = Math.min(slot, count),
          alerts = valid.slice(0, index).concat(invalid, valid.slice(index)),
          { current } = replay.run(
            compile({
              response: { ...warning, evaluate: () => ({ alerts }) },
              postRun: () => ({ state: { count: 1 } }),
            }),
            [zone, chat(2, 1)],
          );
        expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
        expect(current.alerts).toEqual([]);
        expect(current.alertChanges).toEqual([]);
        expect(current.outputOwners.size).toBe(0);
        expect(current.sharedState).toEqual({ count: 0 });
      },
    ),
    {
      numRuns: 50,
      examples: [
        [0, 0, "message"],
        [24, 0, "duration"],
        [24, 12, "message"],
        [24, 24, "duration"],
      ],
    },
  );
});

it("keeps owned response updates on the existing correction-audio path", () => {
  const { frames } = replay.run(
      compile({
        response: {
          ...warning,
          evaluate: () => ({
            alerts: [{ id: "owned", messageKey: "warning", speechKey: "warning" }],
          }),
        },
      }),
      [zone, chat(2, 1), chat(3, 2)],
    ),
    first = alertPresentation.apply([], frames[1]?.alertChanges ?? []),
    second = alertPresentation.apply(first.visible, frames[2]?.alertChanges ?? []);
  expect(first.announce).toHaveLength(1);
  expect(second.visible).toHaveLength(1);
  expect(second.announce).toEqual([]);
});

it("supports typed event groups and keeps territory response state unavailable", () => {
  const definition = {
    id: "territory-response",
    zoneId: "123",
    initialState: () => ({ count: 0 }),
    triggers: [
      {
        id: "group",
        scope: "territory",
        eventGroup: "chat",
        events: {
          gameLog: {
            match: { code: "0038", text: "warn" },
            response: {
              outputMessages: ["warning"],
              evaluate: ({ event, state }) => {
                expectTypeOf(event.code).toEqualTypeOf<string>();
                expectTypeOf(state).toEqualTypeOf<undefined>();
                return { alerts: [{ messageKey: "warning" }] };
              },
            },
            postRun: ({ state }) => {
              expectTypeOf(state).toEqualTypeOf<undefined>();
              return { localState: { completed: 1 } };
            },
          },
        },
      },
    ],
  } satisfies EncounterDefinition<{ count: number }, { chat: "gameLog" }>;
  const { encounter } = compileEncounter(definition, undefined, catalogs),
    { current } = replay.run(encounter, [zone, chat(2, 1)]);
  expect(current.alerts).toMatchObject([{ messageKey: "warning" }]);
  expect(current.contentFailures).toEqual([]);
});

it("keeps condition, guard and suppression ahead of response evaluation", () => {
  const evaluate = vi.fn<ResponseDefinition["evaluate"]>(warning.evaluate),
    encounter = compile({ response: { ...warning, evaluate }, suppressMs: 10 }),
    { frames } = replay.run(encounter, [zone, chat(2, 1), chat(3, 10), chat(4, 11)]);
  expect(evaluate).toHaveBeenCalledTimes(2);
  expect(frames.map((frame) => frame.alerts.length)).toEqual([0, 1, 0, 1]);
  for (const gate of ["condition", "guard"]) {
    const blocked = replay.run(compile({ response: warning, [gate]: () => false }), [
      zone,
      chat(2, 1),
    ]);
    expect(blocked.current.alerts).toEqual([]);
    expect(blocked.current.contentFailures).toEqual([]);
  }
});

it("reads typed shared state after admission and commits completion state once", () => {
  const definition = {
      id: "response-state",
      zoneId: "123",
      initialState: () => ({ count: 0 }),
      triggers: [
        {
          id: "count",
          eventKind: "gameLog",
          match: { code: "0038", text: "warn" },
          updateState: ({ state }) => ({ count: state.count + 1 }),
          response: {
            outputMessages: ["warning"],
            evaluate: ({ state }) => ({
              alerts: [{ messageKey: "warning", values: { count: state.count } }],
            }),
          },
          postRun: ({ state }) => ({ state: { count: state.count + 10 } }),
        },
      ],
    } satisfies EncounterDefinition<{ count: number }>,
    { encounter } = compileEncounter(definition, undefined, catalogs),
    { frames, current } = replay.run(encounter, [zone, chat(2, 1), chat(3, 2)]);
  expect(frames.flatMap((frame) => frame.alerts.map((alert) => alert.values))).toEqual([
    { count: 1 },
    { count: 12 },
  ]);
  expect(current.sharedState).toEqual({ count: 22 });
  expect(current.contentFailures).toEqual([]);
});

it("waits for a successful watch result before evaluating a response", () => {
  const evaluate = vi.fn<ResponseDefinition["evaluate"]>(({ query }) => ({
      alerts: [{ messageKey: "warning", values: { outcome: query?.kind ?? "none" } }],
    })),
    definition = {
      id: "response-watch",
      zoneId: "123",
      triggers: [
        {
          id: "watch",
          eventKind: "gameLog",
          match: { code: "0038", text: "warn" },
          request: () => ({ actorIds: ["10000001"], maxAgeMs: 10, timeoutMs: 1000 }),
          watch: {
            intervalMs: 100,
            timeoutMs: 1000,
            until: ({ query }) => query?.kind === "positions" && query.positions[0]?.x === 1,
          },
          response: { ...warning, evaluate },
        },
      ],
    } satisfies EncounterDefinition,
    { encounter } = compileEncounter(definition, undefined, catalogs),
    { frames, current } = replay.run(encounter, [
      zone,
      chat(2, 1),
      watchReply(3, 2, 0, 0),
      { kind: "tick", sequence: 4, elapsedMs: 102 },
      watchReply(5, 103, 1, 1),
    ]);
  expect(frames[1]?.positionRequests).toMatchObject([{ requestId: "2:0:0" }]);
  expect(frames[2]?.alerts).toEqual([]);
  expect(evaluate).toHaveBeenCalledTimes(1);
  expect(current.alerts).toMatchObject([{ values: { outcome: "positions" } }]);
  expect(current.contentFailures).toEqual([]);
});

it("lets a completion retract an owned alert and cancel pending work in its rule", () => {
  const definition = {
      id: "response-cancellation",
      zoneId: "123",
      triggers: [
        {
          id: "mechanic",
          eventKind: "gameLog",
          match: { code: "0038", text: ["own", "pending", "complete"] },
          delayMs: ({ event }) => (event.text === "pending" ? 10 : 0),
          task: { key: ({ event }) => (event.text === "pending" ? "slow" : "immediate") },
          response: {
            outputMessages: ["warning"],
            evaluate: ({ event }) => ({
              alerts: event.text === "complete" ? [] : [{ id: "owned", messageKey: "warning" }],
            }),
          },
          postRun: ({ event }) =>
            event.text === "complete" ? { retract: ["owned"], cancelTasks: ["slow"] } : undefined,
        },
      ],
    } satisfies EncounterDefinition,
    { encounter } = compileEncounter(definition, undefined, catalogs),
    { frames, current } = replay.run(encounter, [
      zone,
      chat(2, 1, "own"),
      chat(3, 2, "pending"),
      chat(4, 3, "complete"),
      { kind: "tick", sequence: 5, elapsedMs: 12 },
    ]);
  expect(frames[1]?.alertChanges).toMatchObject([{ kind: "upsert" }]);
  expect(frames[3]?.alertChanges).toMatchObject([{ kind: "retract" }]);
  expect(current.alerts).toEqual([]);
  expect(current.logRuleTasks).toEqual([]);
});

// Keep invalid declarations out of execution while checking the public contract on every check.
export const rejectInvalidResponses = (): NonNullable<EncounterDefinition["triggers"]> => [
  // @ts-expect-error Intent: timeline cues do not support trigger responses.
  {
    id: "cue-response",
    on: { kind: "timelineCue", eventId: "event" },
    alert: { messageKey: "warning" },
    response: warning,
  },
  // @ts-expect-error Intent: one trigger must choose a single output declaration.
  {
    id: "two-outputs",
    eventKind: "StartsUsing",
    response: warning,
    alert: { messageKey: "warning" },
  },
  // @ts-expect-error Intent: resolve belongs to the static alert path.
  { id: "resolve", eventKind: "StartsUsing", response: warning, resolve: () => ({}) },
  // @ts-expect-error Intent: outputId belongs to the static alert path.
  { id: "output-id", eventKind: "StartsUsing", response: warning, outputId: () => "owned" },
  {
    id: "completion-alert",
    eventKind: "StartsUsing",
    response: warning,
    // @ts-expect-error Intent: completion cannot add alerts alongside a response.
    postRun: () => ({ alerts: [] }),
  },
  {
    id: "response-state",
    eventKind: "StartsUsing",
    response: {
      outputMessages: ["warning"],
      // @ts-expect-error Intent: a response selects output and cannot return a state transition.
      evaluate: () => ({ alerts: [], state: {} }),
    },
  },
  {
    id: "territory-response",
    scope: "territory",
    eventKind: "StartsUsing",
    response: {
      outputMessages: [],
      evaluate: ({ state, event }) => {
        expectTypeOf(state).toEqualTypeOf<undefined>();
        expectTypeOf(event.castTimeMs).toEqualTypeOf<number>();
        return { alerts: [] };
      },
    },
    // @ts-expect-error Intent: a territory completion cannot replace encounter state.
    postRun: () => ({ state: {} }),
  },
];
