import type { Rule } from "$project/docs/examples/trigger-authoring/profile";
import { profile as sdk } from "$project/docs/examples/trigger-authoring/profile";
import { encounter } from "$project/docs/examples/trigger-authoring/rules";
import { expect, it, vi } from "vite-plus/test";

import { authoring } from "./trigger-authoring";
import type { RuleData } from "./trigger-authoring";

vi.setConfig({ testTimeout: 5000 });

// Only tests name individual fixture entries; the authored module exposes one trigger array.
const { initialState, triggers } = encounter,
  [raidwide, pair, snapshot, positions, eitherEffect, mixed, timeline] = triggers,
  { text } = sdk,
  { rule } = sdk.mechanic(initialState);
type State = ReturnType<typeof initialState>;

it("exports one ordered trigger array without per-trigger exports or SDK helpers", () => {
  const ids = triggers.map((trigger) => trigger.id);
  expect(Object.keys(encounter)).toEqual(["initialState", "outputDefaults", "triggers"]);
  expect(Array.isArray(triggers)).toBe(true);
  expect(ids).toEqual([
    "raidwide",
    "tether-reminder",
    "round-snapshot",
    "position-assignment",
    "effect-change",
    "several-families",
    "timeline",
  ]);
  expect(new Set(ids).size).toBe(triggers.length);
});

it("authors parameterless messages without empty values and retains the declared match", () => {
  expect(raidwide.alert).toEqual({ messageKey: "raidwide" });
  expect(raidwide.on.abilityId).toEqual(["BB14", "C24A"]);
  expect(initialState()).toEqual({ count: 0, targets: [] });
  expect(timeline.beforeMs).toBe(3000);
  expect(eitherEffect.on.kind).toEqual(["GainsEffect", "LosesEffect"]);
  expect(mixed.on).toHaveLength(2);
});

it("lowers concise and explicit output forms to the same validated outcome", () => {
  const message = text("raidwide"),
    expected = { alerts: [{ id: "default", messageKey: "raidwide" }], kind: "resolved" };
  expect(authoring.normalize(message, "default")).toEqual(expected);
  expect(authoring.normalize([{ ...message, id: "default" }], "unused")).toEqual(expected);
  expect(authoring.normalize(expected, "unused")).toEqual(expected);
  expect(authoring.normalize(undefined, "default")).toEqual({ kind: "none" });
  expect(
    authoring.normalize(
      {
        alert: text("unknown", { reason: "Missing actor" }),
        kind: "unknown",
        reason: "Missing actor",
      },
      "fallback",
    ),
  ).toEqual({
    alert: { id: "fallback", messageKey: "unknown", values: { reason: "Missing actor" } },
    kind: "unknown",
    reason: "Missing actor",
  });
});

it("inherits encounter output defaults while retaining explicit opt-outs", () => {
  const defaults = { durationMs: 5000, severity: "alert", sound: "powerUp", speech: true } as const,
    override = {
      durationMs: 0,
      messageKey: "raidwide",
      severity: "info",
      sound: null,
      speech: false,
    } as const;
  expect(authoring.normalize(text("raidwide"), "single", defaults)).toEqual({
    alerts: [{ ...defaults, id: "single", messageKey: "raidwide" }],
    kind: "resolved",
  });
  const expected = { ...override, id: "single" };
  expect(authoring.normalize(override, "single", defaults)).toEqual({
    alerts: [expected],
    kind: "resolved",
  });
  expect(authoring.normalize([expected], "unused", defaults)).toEqual({
    alerts: [expected],
    kind: "resolved",
  });
  expect(authoring.normalize({ alerts: [expected], kind: "resolved" }, "unused", defaults)).toEqual(
    { alerts: [expected], kind: "resolved" },
  );
  expect(
    authoring.normalize(
      { alert: override, kind: "unknown", reason: "missing" },
      "single",
      defaults,
    ),
  ).toEqual({ alert: expected, kind: "unknown", reason: "missing" });
  expect(authoring.normalize(undefined, "none", defaults)).toEqual({ kind: "none" });
  expect(
    authoring.normalize({ durationMs: undefined, messageKey: "raidwide" }, "single", defaults),
  ).toEqual({ alerts: [{ ...defaults, id: "single", messageKey: "raidwide" }], kind: "resolved" });
  expect(() => authoring.normalize(undefined, "none", { durationMs: -1 })).toThrow(
    "Too small: expected number to be >=0",
  );
});

it.each([
  [{ messageKey: "raidwide" }],
  [
    { id: "same", messageKey: "raidwide" },
    { id: "same", messageKey: "spread" },
  ],
  { messageKey: "raidwide", values: { count: Number.NaN } },
  { durationMs: -1, messageKey: "raidwide" },
  { messageKey: "raidwide", typo: true },
])("rejects invalid output instead of expanding an unsafe shorthand %#", (raw) => {
  expect(() => authoring.normalize(raw, "default")).toThrow(
    /(Concurrent output IDs|Invalid input|Too small|Unrecognized key)/,
  );
});

it("uses retained event fields and current state without redundant capture", () => {
  const identity = { instanceId: "mechanic", invocationId: "call", sourceId: "replay" },
    event = {
      count: "01",
      durationMs: 23_000,
      effectId: "DAF",
      kind: "GainsEffect",
      sourceId: "boss",
      targetId: "P1",
    } as const,
    base = { event, identity, nowMs: 0, state: initialState() },
    collected = pair.preRun?.(base);
  expect(collected).toEqual({ state: { count: 1, targets: [] } });
  const context = { ...base, capture: undefined, state: { count: 3, targets: [] } };
  if (typeof pair.delayMs !== "function") {
    throw new Error("Missing dynamic delay");
  }
  expect(pair.delayMs(context)).toBe(14_250);
  expect(pair.resolve?.({ ...context, requestCapture: undefined, results: {} })).toEqual({
    durationMs: 23_000,
    messageKey: "personal",
    values: { action: "P1", order: 3 },
  });
});

it("checks a single annotated snapshot object independently of hook property order", () => {
  const base = {
      event: {
        abilityId: "A001",
        castTimeMs: 5000,
        kind: "StartsUsing",
        sourceId: "boss",
        targetId: "P1",
      } as const,
      identity: { instanceId: "mechanic", invocationId: "call", sourceId: "replay" },
      nowMs: 0,
      state: initialState(),
    },
    prepared = snapshot.preRun(base),
    context = { ...base, capture: prepared.capture };
  expect(snapshot.guard(context)).toBe(true);
  expect(snapshot.guard({ ...context, state: { count: 1, targets: [] } })).toBe(false);
  expect(snapshot.resolve({ ...context, requestCapture: undefined, results: {} })).toEqual({
    messageKey: "personal",
    values: { action: "P1", order: 0 },
  });
});

it("preserves shared-field kind alternatives in annotated objects", () => {
  const change = {
    id: "annotated-change",
    on: { effectId: ["D65", "DC6"], kind: ["GainsEffect", "LosesEffect"] },
    preRun: ({ state }) => ({ capture: { round: state.count } }),
    resolve: ({ capture, event }) => {
      if (event.kind === "GainsEffect") {
        return { ...text("spread"), durationMs: event.durationMs };
      }
      return text("personal", { action: event.targetId, order: capture.round });
    },
  } satisfies Rule<"GainsEffect" | "LosesEffect", State, { capture: { round: number } }>;
  expect(change.on.kind).toEqual(["GainsEffect", "LosesEffect"]);
});

it("preserves family-specific OR clauses in annotated objects", () => {
  const change = {
    id: "annotated-or",
    on: [
      { effectId: "D65", kind: "GainsEffect" },
      { abilityId: "A001", kind: "StartsUsing" },
    ],
    preRun: ({ state }) => ({ capture: { round: state.count } }),
    resolve: ({ capture, event }) => {
      if (event.kind === "StartsUsing") {
        return text("personal", { action: event.abilityId, order: capture.round });
      }
      return { ...text("spread"), durationMs: event.durationMs };
    },
  } satisfies Rule<"GainsEffect" | "StartsUsing", State, { capture: { round: number } }>;
  expect(change.on).toHaveLength(2);
});

it("carries typed request evidence and handles unavailable outcomes explicitly", () => {
  const base = {
      capture: undefined,
      event: {
        abilityId: "A001",
        castTimeMs: 5000,
        kind: "StartsUsing",
        sourceId: "boss",
        targetId: "P1",
      } as const,
      identity: { instanceId: "mechanic", invocationId: "call", sourceId: "replay" },
      nowMs: 500,
      state: initialState(),
    },
    request = positions.request(base);
  expect(request.queries.positions).toEqual({
    query: { ids: ["P1"], kind: "combatantsById" },
    timeoutMs: 1000,
  });
  expect(
    positions.resolve({
      ...base,
      requestCapture: request.capture,
      results: { positions: { kind: "timedOut", reason: "Query timeout" } },
    }),
  ).toEqual({ kind: "unknown", reason: "Query timeout" });
  const reply = {
      ...base,
      requestCapture: request.capture,
      results: {
        positions: { kind: "available", sampledAtMs: 500, value: [{ id: "P1", x: 100, y: 100 }] },
      },
    } as const,
    outcome = authoring.normalize(positions.resolve(reply), "assignment");
  expect(outcome).toEqual({
    alerts: [{ id: "assignment", messageKey: "personal", values: { action: "P1", order: 0 } }],
    kind: "resolved",
  });
  expect(positions.postRun({ ...reply, outcome })).toEqual({ state: { count: 1, targets: [] } });
  for (const value of [[], [{ id: "unrequested", x: 100, y: 100 }]]) {
    expect(
      positions.resolve({
        ...reply,
        results: { positions: { kind: "available", sampledAtMs: 500, value } },
      }),
    ).toEqual({ kind: "unknown", reason: "Requested position coverage unavailable" });
  }
});

it("keeps ordinary object variants separate", () => {
  const common = {
      alert: text("raidwide"),
      id: "strategy-variant",
      on: { kind: "GainsEffect" },
    } as const,
    immediate = rule(common),
    delayed = rule({ ...common, alert: text("spread"), delayMs: 1000, task: { mode: "once" } });
  expect(immediate.delayMs).toBeUndefined();
  expect(immediate.alert?.messageKey).toBe("raidwide");
  expect(delayed.delayMs).toBe(1000);
  // oxlint-disable-next-line unicorn/no-array-sort -- Sort a fresh key list on the ES2022 target.
  expect(Object.keys(delayed).sort()).toEqual(["alert", "delayMs", "id", "on", "task"]);
});

// Intentional invalid reads below produce error types; do not hide unsafe types in the actual interface.
/* oxlint-disable typescript/no-unsafe-assignment, typescript/no-unsafe-call, typescript/no-unsafe-member-access -- Negative compiler examples deliberately access unavailable fields. */
// These examples are checked by the ordinary project type check, never executed as a scheduler.
export const rejectInvalidAuthoring = (): void => {
  // @ts-expect-error Intent: a required interpolation variable cannot be omitted.
  text("personal");
  // @ts-expect-error Intent: a parameterless message cannot accept invented variables.
  text("raidwide", { wrong: 1 });
  // @ts-expect-error Intent: the raw hexadecimal effect parameter is not a numeric stack count.
  rule({ id: "bad-count", on: { count: [1, 2], kind: "GainsEffect" } });
  // @ts-expect-error Intent: no matcher field accepts an empty alternative list.
  rule({ id: "empty", on: { effectId: [], kind: "GainsEffect" } });
  // @ts-expect-error Intent: reject event fields belonging to a different family.
  rule({ id: "wrong-family", on: { abilityId: "A", kind: "GainsEffect" } });
  // @ts-expect-error Intent: a multi-kind clause can only constrain shared fields.
  rule({ id: "not-shared", on: { durationMs: 1000, kind: ["GainsEffect", "LosesEffect"] } });
  // @ts-expect-error Intent: spelling errors must not weaken a matcher silently.
  rule({ id: "misspelled", on: { effectID: "D65", kind: "GainsEffect" } });
  // @ts-expect-error Intent: timeline lead time is not a raw event matching/delay setting.
  rule({ beforeMs: 1000, id: "not-timeline", on: { kind: "StartsUsing" } });
  // @ts-expect-error Intent: generated timeline identifiers are completed and checked.
  rule({ id: "unknown-event", on: { eventId: "latent5", kind: "timelineCue" } });
  rule({
    id: "unnamed-many",
    on: { kind: "StartsUsing" },
    // @ts-expect-error Intent: multiple concurrent alerts require stable local output names.
    resolve: () => [text("raidwide"), text("spread")],
  });
  // @ts-expect-error Intent: static alert and resolver are mutually exclusive.
  rule({
    alert: text("raidwide"),
    id: "two-output-paths",
    on: { kind: "StartsUsing" },
    resolve: () => text("spread"),
  });
  rule({
    id: "bad-event-read",
    on: { kind: "LosesEffect" },
    resolve: ({ event }) => {
      // @ts-expect-error Intent: removal events do not promise a duration.
      return { ...text("spread"), durationMs: event.durationMs };
    },
  });
  rule({
    id: "missing-capture",
    on: { kind: "GainsEffect" },
    resolve: ({ capture }) => {
      // @ts-expect-error Intent: a rule without preRun cannot read invented capture data.
      return text("personal", { action: capture.player, order: 1 });
    },
  });
  rule({
    id: "read-only",
    on: { kind: "GainsEffect" },
    preRun: ({ state }) => {
      // @ts-expect-error Intent: author callbacks return transitions instead of mutating shared state.
      state.targets.push("P1");
      return {};
    },
  });
  rule({
    id: "observed-input",
    on: { kind: "GainsEffect" },
    preRun: ({ event }) => {
      // @ts-expect-error Intent: observed source facts cannot be rewritten by content.
      event.targetId = "somebody-else";
      return {};
    },
  });
  rule({
    // @ts-expect-error Intent: condition and guard must return booleans, not asynchronous work.
    guard: async () => Promise.resolve(true),
    id: "guard-result",
    on: { kind: "GainsEffect" },
  });
};

export const rejectInvalidCaptureAndQueries = (): readonly unknown[] => {
  const requestResult = {
    id: "request-result",
    on: { kind: "GainsEffect" },
    request: () => ({
      queries: { positions: { query: { ids: ["P1"], kind: "combatantsById" }, timeoutMs: 1000 } },
    }),
    resolve: ({ results }) => {
      // @ts-expect-error Intent: query failure is not an available combatant snapshot.
      return text("personal", { action: results.positions.value[0].id, order: 1 });
    },
  } satisfies Rule<"GainsEffect", State, { queries: { positions: "combatantsById" } }>;
  const failure = {
    id: "capture-failure",
    on: { kind: "GainsEffect" },
    onError: ({ capture }) => {
      // @ts-expect-error Intent: preRun may fail before committing its capture.
      return { state: { count: 1, targets: [capture.target] } };
    },
    preRun: ({ event }) => ({ capture: { target: event.targetId } }),
  } satisfies Rule<"GainsEffect", State, { capture: { target: string } }>;
  // oxlint-disable-next-line typescript/no-generated-empty-object-type -- Capture checks do not need a query catalog.
  const badData: RuleData<Record<never, never>> = {
    // @ts-expect-error Intent: captures must be plain replayable data, not executable closures.
    capture: { read: () => "P1" },
  };
  // @ts-expect-error Intent: declaring a snapshot also requires its preparation hook.
  const unprepared = { id: "unprepared", on: { kind: "StartsUsing" } } satisfies Rule<
    "StartsUsing",
    State,
    { capture: { round: number } }
  >;
  const emptyCapture = {
    id: "empty-capture",
    on: { kind: "StartsUsing" },
    // @ts-expect-error Intent: declared snapshot data cannot be omitted from the hook result.
    preRun: () => ({}),
  } satisfies Rule<"StartsUsing", State, { capture: { round: number } }>;
  // @ts-expect-error Intent: annotated multi-kind clauses cannot constrain non-shared fields.
  const badOn: Rule<"GainsEffect" | "LosesEffect", State>["on"] = {
    durationMs: 1000,
    kind: ["GainsEffect", "LosesEffect"],
  };
  // @ts-expect-error Intent: declared query results cannot exist without a request hook.
  const noRequest = { id: "no-request", on: { kind: "StartsUsing" } } satisfies Rule<
    "StartsUsing",
    State,
    { queries: { positions: "combatantsById" } }
  >;
  // @ts-expect-error Intent: the removed builder is not an alternative authoring entry point.
  const removedBuilder = sdk.staged;
  // @ts-expect-error Intent: declarations are ordinary objects, not fluent builders.
  const removedMethod = pair.build;
  return [
    requestResult,
    failure,
    badData,
    unprepared,
    emptyCapture,
    noRequest,
    badOn,
    removedBuilder,
    removedMethod,
  ];
};
