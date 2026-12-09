import { runEncounter } from "$project/tests/helpers/encounter-driver";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { alertPresentation } from "$src/engine/alert-presentation";
import { content } from "$src/engine/content";
import { session } from "$src/engine/session/session";
import { assert, constantFrom, integer, property } from "fast-check";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import type { EncounterDefinition, ResponseDefinition } from "./authoring";
import { compileEncounter } from "./compile-encounter";
import { callout, responses } from "./global/responses";

vi.setConfig({ testTimeout: 5000 });

type ResponseOverrides = Partial<
  Pick<NonNullable<Parameters<typeof compileEncounter>[0]["triggers"]>[number], "id">
> & {
  alert?: { messageKey: string; speechKey?: string };
  capture?: unknown;
  delayMs?: unknown;
  outputId?: unknown;
  postRun?: unknown;
  request?: unknown;
  resolve?: unknown;
  response?: unknown;
  suppressMs?: unknown;
};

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
  compile = (options: ResponseOverrides, sources = catalogs) =>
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
      'timeline 2 "Responses" { start "GameLog" code="0038" line="warn"; wipe "GameLog" code="0038" line="wipe";}',
      sources,
    ).encounter,
  fail = () => {
    throw new Error("Callback failure");
  },
  warning: ResponseDefinition = {
    evaluate: () => ({ alerts: [{ messageKey: "warning" }] }),
  };

it("prepares catalog contracts without evaluating responses during compilation", () => {
  const evaluate = vi.fn<ResponseDefinition["evaluate"]>(() => ({
      alerts: [{ messageKey: "warning", speechKey: "spoken", values: { player: "Player" } }],
    })),
    encounter = compile({
      response: { evaluate },
    });
  expect(evaluate).not.toHaveBeenCalled();
  expect(session.create(encounter).encounter.messageContract).toMatchObject({
    warning: [],
    spoken: ["player"],
  });
  const { session: current } = runEncounter(encounter, [zone, chat(2, 1)]);
  expect(evaluate).toHaveBeenCalledTimes(1);
  expect(current.contentFailures).toEqual([]);
  expect(current.alerts).toMatchObject([{ messageKey: "warning", speechKey: "spoken" }]);
});

it.each(["alert", "resolve", "outputId"])("rejects response combined with %s", (field) => {
  expect(() => compile({ response: warning, [field]: {} })).toThrow("cannot be combined");
});

it("validates required parameters when a shared factory overrides its speech key", () => {
  const encounter = compile({ response: responses.aoe({ speechKey: "spoken" }) }),
    { session: current } = runEncounter(encounter, [zone, chat(2, 1)]);
  expect(current.encounter.messageContract).toMatchObject({
    "global.aoe": [],
    spoken: ["player"],
  });
  expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
  expect(current.alerts).toEqual([]);
});

it.each([
  { language: "en", display: "Warning", speech: "Move Player" },
  { language: "ko", display: "경고", speech: "Player 이동" },
])(
  "renders independent display and speech keys in $language",
  async ({ language, display, speech }) => {
    const encounter = compile({
      postRun: () => ({
        alerts: [
          callout("warning", { id: "move", speechKey: "spoken", values: { player: "Player" } }),
        ],
      }),
    });
    const run = runEncounter(encounter, [zone, chat(2, 1)]);
    const presented = alertPresentation.apply([], run.changes);
    const i18n = await content.createI18n(language, {
      en: content.readCatalog(catalogs.en),
      ko: content.readCatalog(catalogs.ko),
    });
    expect(
      presented.visible.map(({ messageKey, values }) =>
        content.translate(i18n, messageKey, { values }),
      ),
    ).toMatchObject([{ kind: "translated", text: display }]);
    expect(
      presented.announce.map(({ speechKey, values }) =>
        content.translate(i18n, speechKey ?? "", { values }),
      ),
    ).toMatchObject([{ kind: "translated", text: speech }]);
    expect(run.failures).toEqual([]);
  },
);

it("rejects a response without an evaluate callback", () => {
  expect(() => compile({ response: { evaluate: "callback" } })).toThrow("Invalid input");
});

it("rejects unknown static display and speech keys during compilation", () => {
  expect(() => compile({ alert: { messageKey: "missing" } })).toThrow("Unknown alert message");
  expect(() => compile({ alert: { messageKey: "warning", speechKey: "missing" } })).toThrow(
    "Unknown alert message",
  );
});

it("resolves long message keys from the catalog without per-rule declarations", () => {
  const key = "k".repeat(65),
    source = `[messages]\nwarning="Warning"\n${key}="Warning"`;
  const encounter = compile(
      {
        response: {
          evaluate: () => ({ alerts: [{ messageKey: key }] }),
        },
      },
      { en: source, ko: source },
    ),
    { session: current } = runEncounter(encounter, [zone, chat(2, 1)]);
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
  const { session: current } = runEncounter(
    compile({
      response: { evaluate: () => selection },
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
  const { session: current } = runEncounter(
    compile({ response: warning, postRun: () => completion }),
    [zone, chat(2, 1)],
  );
  expect(current.contentFailures).toMatchObject([{ reason: "invalidResult" }]);
  expect(current.alerts).toEqual([]);
});

it.each(["response", "completion"])("reports a %s exception without partial output", (stage) => {
  const { session: current } = runEncounter(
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
    { frames, session: current } = runEncounter(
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
  let invalidation: InputFixture = { kind, elapsedMs: 5, sequence: 3 };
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
  const { session: current } = runEncounter(
    compile({ response: { ...warning, evaluate }, delayMs: 10 }),
    [zone, chat(2, 1), invalidation, { kind: "tick", sequence: 4, elapsedMs: 11 }],
  );
  expect(evaluate).not.toHaveBeenCalled();
  expect(current.alerts).toEqual([]);
});

it("preserves the order of generated response batches, including empty and alliance-sized outputs", () => {
  assert(
    property(integer({ min: 0, max: 48 }), (count) => {
      const { session: current } = runEncounter(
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
          { session: current } = runEncounter(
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
  const { frames } = runEncounter(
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
    { session: current } = runEncounter(encounter, [zone, chat(2, 1)]);
  expect(current.alerts).toMatchObject([{ messageKey: "warning" }]);
  expect(current.contentFailures).toEqual([]);
});

it("keeps condition, guard and suppression ahead of response evaluation", () => {
  const evaluate = vi.fn<ResponseDefinition["evaluate"]>(warning.evaluate),
    encounter = compile({ response: { ...warning, evaluate }, suppressMs: 10 }),
    { frames } = runEncounter(encounter, [zone, chat(2, 1), chat(3, 10), chat(4, 11)]);
  expect(evaluate).toHaveBeenCalledTimes(2);
  expect(frames.map((frame) => frame.alerts.length)).toEqual([0, 1, 0, 1]);
  for (const gate of ["condition", "guard"]) {
    const blocked = runEncounter(compile({ response: warning, [gate]: () => false }), [
      zone,
      chat(2, 1),
    ]);
    expect(blocked.session.alerts).toEqual([]);
    expect(blocked.session.contentFailures).toEqual([]);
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
            evaluate: ({ state }) => ({
              alerts: [{ messageKey: "warning", values: { count: state.count } }],
            }),
          },
          postRun: ({ state }) => ({ state: { count: state.count + 10 } }),
        },
      ],
    } satisfies EncounterDefinition<{ count: number }>,
    { encounter } = compileEncounter(definition, undefined, catalogs),
    { alerts, session: current } = runEncounter(encounter, [zone, chat(2, 1), chat(3, 2)]);
  expect(alerts.map((alert) => alert.values)).toEqual([{ count: 1 }, { count: 12 }]);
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
    run = runEncounter(encounter, [zone, chat(2, 1)]);
  run.reply(2, run.request(), {
    kind: "positions",
    positions: [{ actorId: "10000001", sampledAtMs: 2, x: 0, y: 0 }],
  });
  expect(run.alerts).toEqual([]);
  expect(evaluate).not.toHaveBeenCalled();
  const retry = run.request(run.tick(102));
  run.reply(103, retry, {
    kind: "positions",
    positions: [{ actorId: "10000001", sampledAtMs: 103, x: 1, y: 0 }],
  });
  expect(evaluate).toHaveBeenCalledTimes(1);
  expect(run.alerts).toMatchObject([{ values: { outcome: "positions" } }]);
  expect(run.failures).toEqual([]);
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
    { frames, session: current } = runEncounter(encounter, [
      zone,
      chat(2, 1, "own"),
      chat(3, 2, "pending"),
      chat(4, 3, "complete"),
      { kind: "tick", sequence: 5, elapsedMs: 12 },
    ]);
  expect(frames[1]?.alertChanges).toMatchObject([{ kind: "upsert", operation: "emitted" }]);
  expect(frames[3]?.alertChanges).toMatchObject([{ kind: "retract" }]);
  expect(current.alerts).toEqual([]);
  expect(current.logRuleTasks).toEqual([]);
});

it("publishes owned alert changes with one announcement across update and restoration", () => {
  const { frames } = runEncounter(
    compile({
      postRun: ({ nowMs }: { nowMs: number }) =>
        nowMs === 3
          ? { retract: ["owned"] }
          : { alerts: [callout("warning", { id: "owned", sound: "powerUp" })] },
    }),
    [zone, chat(2, 1), chat(3, 2), chat(4, 3), chat(5, 4)],
  );
  expect(frames.slice(1).map(({ alertChanges }) => alertChanges)).toMatchObject([
    [{ kind: "upsert", operation: "emitted", alert: { sound: "powerUp" } }],
    [{ kind: "upsert", operation: "updated", alert: { sound: undefined } }],
    [{ kind: "retract" }],
    [{ kind: "upsert", operation: "restored", alert: { sound: undefined } }],
  ]);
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
      // @ts-expect-error Intent: a response selects output and cannot return a state transition.
      evaluate: () => ({ alerts: [], state: {} }),
    },
  },
  {
    id: "territory-response",
    scope: "territory",
    eventKind: "StartsUsing",
    response: {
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

it.each(["postRun", "response"] as const)(
  "preserves absolute expiry through sparse %s delivery",
  (hook) => {
    const alerts = [callout("warning", { expiresAtMs: 30, sound: "powerUp" })];
    const output =
      hook === "response"
        ? { response: { evaluate: () => ({ alerts }) } }
        : { postRun: () => ({ alerts }) };
    const run = runEncounter(compile({ ...output, delayMs: 10 }), [zone, chat(2, 1)]);
    run.tick(20);
    expect(run.alerts).toMatchObject([
      { messageKey: "warning", dueMs: 11, durationMs: 19, speechKey: "warning", sound: "powerUp" },
    ]);
    expect(run.failures).toEqual([]);
  },
);

it.each([
  { replyAtMs: 10, absoluteDurationMs: 20 },
  { replyAtMs: 20, absoluteDurationMs: 10 },
  { replyAtMs: 30, absoluteDurationMs: null },
])(
  "separates reply-relative duration and absolute expiry at $replyAtMs ms",
  ({ replyAtMs, absoluteDurationMs }) => {
    const encounter = compile({
      request: () => ({ actorIds: ["10000001"], maxAgeMs: 10, timeoutMs: 100 }),
      postRun: () => ({
        alerts: [
          callout("warning", { id: "relative", durationMs: 20 }),
          callout("warning", { id: "absolute", expiresAtMs: 30 }),
        ],
      }),
    });
    const run = runEncounter(encounter, [zone, chat(2, 10)]);
    expect(run.changes).toEqual([]);
    run.reply(replyAtMs, run.request(), {
      kind: "positions",
      positions: [{ actorId: "10000001", sampledAtMs: replyAtMs, x: 1, y: 0 }],
    });
    const { visible, announce } = alertPresentation.apply([], run.changes);
    const expected = [{ dueMs: replyAtMs, durationMs: 20 }];
    if (absoluteDurationMs !== null) {
      expected.push({ dueMs: replyAtMs, durationMs: absoluteDurationMs });
    }
    expect(visible).toMatchObject(expected);
    expect(announce).toEqual(visible);
    expect(run.failures).toEqual([]);
  },
);

it.each([11, 20])(
  "silences expired output at %s ms while committing completed mechanic state",
  (expiresAtMs) => {
    const encounter = compile({
      delayMs: 10,
      postRun: () => ({
        state: { count: 1 },
        alerts: [callout("warning", { expiresAtMs, sound: "powerUp" })],
      }),
    });
    const run = runEncounter(encounter, [zone, chat(2, 1)]);
    run.tick(20);
    expect(run.alerts).toEqual([]);
    expect(run.changes).toEqual([]);
    expect(run.session.sharedState).toEqual({ count: 1 });
    expect(run.failures).toEqual([]);
  },
);

it("retracts an owned alert when its replacement has already expired", () => {
  const encounter = compile({
    postRun: ({ nowMs }: { nowMs: number }) => ({
      alerts: [callout("warning", { id: "owned", expiresAtMs: nowMs === 1 ? 50 : 20 })],
    }),
  });
  const run = runEncounter(encounter, [zone, chat(2, 1)]);
  const shown = alertPresentation.apply([], run.session.alertChanges);
  run.log(20, "ChatLog 00:0038::warn");
  const cleared = alertPresentation.apply(shown.visible, run.session.alertChanges);
  expect(shown.visible).toHaveLength(1);
  expect(run.session.alertChanges).toMatchObject([{ kind: "retract" }]);
  expect(cleared).toEqual({ visible: [], announce: [] });
  expect(run.failures).toEqual([]);
});

it.each([
  { expiresAtMs: 30, durationMs: 10 },
  { expiresAtMs: -1 },
  { expiresAtMs: Number.MAX_SAFE_INTEGER + 1 },
])("rolls back a batch with invalid expiry %j even when another output is valid", (invalid) => {
  const encounter = compile({
    postRun: () => ({
      state: { count: 1 },
      alerts: [callout("warning"), { messageKey: "warning", ...invalid }],
    }),
  });
  const run = runEncounter(encounter, [zone, chat(2, 1)]);
  expect(run.alerts).toEqual([]);
  expect(run.session.sharedState).toEqual({ count: 0 });
  expect(run.failures).toMatchObject([{ reason: "invalidResult" }]);
});

it("prepares the entire output batch before retracting alerts or committing completion state", () => {
  const encounter = compile({
    postRun: ({ nowMs }: { nowMs: number }) =>
      nowMs === 1
        ? { alerts: [callout("warning", { id: "owned" })] }
        : {
            state: { count: 1 },
            retract: ["owned"],
            alerts: [
              callout("warning"),
              callout("warning", { durationMs: Number.MAX_SAFE_INTEGER }),
            ],
          },
  });
  const run = runEncounter(encounter, [zone, chat(2, 1)]);
  const shown = alertPresentation.apply([], run.session.alertChanges);
  run.log(2, "ChatLog 00:0038::warn");
  expect(run.session.alerts).toEqual([]);
  expect(run.session.alertChanges).toEqual([]);
  expect(run.session.sharedState).toEqual({ count: 0 });
  expect(run.failures).toMatchObject([{ reason: "exception" }]);
  expect(alertPresentation.apply(shown.visible, run.session.alertChanges).visible).toEqual(
    shown.visible,
  );
});
