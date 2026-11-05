import type { Event, Rule } from "$project/tests/reference/mechanic-contract";
import { mechanicPilot as pilot } from "$project/tests/reference/mechanic-pilot";
// Explicit times expose admission, collection, and continuation order.
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const input = (sequence: number, atMs: number, event: Event) => ({
    atMs,
    event,
    sequence,
    sourceId: "fixture",
  }),
  initial = { count: 0 },
  delayed: Rule<typeof initial> = {
    delayMs: 100,
    id: "collect",
    on: [{ id: ["A", "B"], kind: ["timelineCue"] }, { kind: "timelineCue" }],
    policy: "once",
    postRun: (data) => {
      data.count += 10;
    },
    preRun: (data) => {
      data.count += 1;
      return { original: data.count };
    },
    resolve: ({ capture, data }) => ({
      alerts: [
        {
          id: "call",
          messageKey: "result",
          values: { count: data.count, original: Number(capture.original) },
        },
      ],
    }),
  };

describe("portable mechanic execution transactions", () => {
  it("matches alternatives on any scalar field and routes OR clauses only once", () => {
    expect(
      pilot.matches(
        { eventId: "cleave", kind: "timelineCue", visible: false },
        { eventId: ["cleave", "stack"], visible: [true, false] },
      ),
    ).toBe(true);
    expect(
      pilot.matches(
        { durationMs: 5, id: "B", kind: "timelineCue", targetId: "P" },
        { durationMs: [0, 5], id: ["A", "B"], kind: ["timelineCue"], targetId: ["P", "Q"] },
      ),
    ).toBe(true);
    expect(pilot.matches({ durationMs: 6, id: "B", kind: "tick" }, { durationMs: [0, 5] })).toBe(
      false,
    );
    const frame = pilot.step(
      pilot.create(initial),
      [delayed],
      initial,
      input(1, 0, { id: "A", kind: "timelineCue" }),
    );
    expect(frame.data.count).toBe(1);
    expect(frame.tasks).toHaveLength(1);
  });

  it("collects each admitted input, retains first capture/deadline, and resolves with current data", () => {
    const first = pilot.step(
        pilot.create(initial),
        [delayed],
        initial,
        input(1, 0, { id: "A", kind: "timelineCue" }),
      ),
      second = pilot.step(
        first,
        [delayed],
        initial,
        input(2, 50, { id: "B", kind: "timelineCue" }),
      ),
      resolved = pilot.step(second, [delayed], initial, input(3, 100, { kind: "tick" }));
    expect(second.trace.some((entry) => entry.stage === "coalesced")).toBe(true);
    expect(resolved.alerts.call?.values).toEqual({ count: 2, original: 1 });
    expect(resolved.data.count).toBe(12);
    expect(first.data.count).toBe(1);
    expect(Object.isFrozen(first.data)).toBe(true);
  });

  it("applies suppression before condition and preRun, unlike continuation coalescing", () => {
    const rule = { ...delayed, suppressMs: 1000 },
      first = pilot.step(
        pilot.create(initial),
        [rule],
        initial,
        input(1, 0, { id: "A", kind: "timelineCue" }),
      ),
      second = pilot.step(first, [rule], initial, input(2, 50, { id: "B", kind: "timelineCue" }));
    expect(second.data.count).toBe(1);
    expect(second.trace).toContainEqual({ atMs: 50, ruleId: "collect", stage: "suppressed" });
  });

  it("replaces pending work and updates/retracts the same output without repeating sound", () => {
    const rule = { ...delayed, policy: "replace" } as const,
      first = pilot.step(
        pilot.create(initial),
        [rule],
        initial,
        input(1, 0, { id: "A", kind: "timelineCue" }),
      ),
      replaced = pilot.step(first, [rule], initial, input(2, 50, { id: "B", kind: "timelineCue" })),
      early = pilot.step(replaced, [rule], initial, input(3, 100, { kind: "tick" })),
      resolved = pilot.step(early, [rule], initial, input(4, 150, { kind: "tick" })),
      again = pilot.step(
        resolved,
        [rule],
        initial,
        input(5, 200, { id: "A", kind: "timelineCue" }),
      ),
      updated = pilot.step(again, [rule], initial, input(6, 300, { kind: "tick" })),
      reset = pilot.step(updated, [rule], initial, input(7, 400, { kind: "reset" }));
    expect(early.alerts.call).toBeUndefined();
    expect(resolved.changes[0]?.sound).toBe(true);
    expect(updated.changes[0]?.sound).toBe(false);
    expect(reset.changes).toEqual([{ id: "call", kind: "retract", sound: false }]);
    expect(reset.tasks).toEqual([]);
    expect(reset.data).toEqual(initial);
    expect(reset.generation).toBe(2);
  });

  it("commits collectors before equal-deadline decisions even with reversed packet arrival", () => {
    const collector: Rule<typeof initial> = {
        delayMs: 100,
        id: "collector",
        on: { id: "B", kind: "timelineCue" },
        postRun: (data) => {
          data.count += 1;
        },
      },
      resolver: Rule<typeof initial> = {
        delayMs: 100,
        id: "decision",
        on: { id: "A", kind: "timelineCue" },
        resolve: ({ data }) => ({
          alerts: [{ id: "call", messageKey: "result", values: { count: data.count } }],
        }),
      },
      rules = [collector, resolver],
      first = pilot.step(
        pilot.create(initial),
        rules,
        initial,
        input(1, 0, { id: "A", kind: "timelineCue" }),
      ),
      second = pilot.step(first, rules, initial, input(2, 0, { id: "B", kind: "timelineCue" })),
      result = pilot.step(second, rules, initial, input(3, 100, { kind: "tick" }));
    expect(result.alerts.call?.values?.count).toBe(1);
  });

  it("rolls back failed resolve/postRun while retaining an already committed collector", () => {
    const broken: Rule<typeof initial> = {
        ...delayed,
        postRun: (data) => {
          data.count = 999;
          throw new Error("postRun failed");
        },
      },
      first = pilot.step(
        pilot.create(initial),
        [broken],
        initial,
        input(1, 0, { id: "A", kind: "timelineCue" }),
      ),
      failed = pilot.step(first, [broken], initial, input(2, 100, { kind: "tick" }));
    expect(failed.data.count).toBe(1);
    expect(failed.alerts).toEqual({});
    expect(
      failed.trace.some(
        (entry) => entry.stage === "error" && entry.detail?.includes("postRun failed") === true,
      ),
    ).toBe(true);
  });

  it.each([
    { delayMs: -1 },
    { delayMs: Number.MAX_SAFE_INTEGER },
    {
      key: () => {
        throw new Error("key failed");
      },
    },
    {
      delayMs: () => {
        throw new Error("delay failed");
      },
    },
  ])("retains collection when continuation scheduling fails (%#)", (failure) => {
    const broken: Rule<typeof initial> = { ...delayed, ...failure },
      observer: Rule<typeof initial> = {
        id: "observe-collection",
        on: { kind: "timelineCue" },
        postRun: (data) => {
          data.count *= 2;
        },
      },
      first = pilot.step(
        pilot.create(initial),
        [broken, observer],
        initial,
        input(1, 1, { id: "A", kind: "timelineCue" }),
      );
    expect(first.data.count).toBe(2);
    expect(first.tasks).toEqual([]);
    expect(first.trace).toContainEqual(
      expect.objectContaining({ ruleId: "collect", stage: "error" }),
    );
  });

  it.each(["sourceLost", "reset"] as const)("cancels pending continuations on %s", (kind) => {
    const first = pilot.step(
        pilot.create(initial),
        [delayed],
        initial,
        input(1, 0, { id: "A", kind: "timelineCue" }),
      ),
      cancelled = pilot.step(first, [delayed], initial, input(2, 50, { kind })),
      later = pilot.step(cancelled, [delayed], initial, input(3, 1000, { kind: "tick" }));
    expect(later.alerts).toEqual({});
    expect(later.data).toEqual(initial);
    expect(cancelled.trace[0]?.stage).toBe("cancelled");
  });

  it.each([
    input(2, 20, { actorId: "", heading: 0, kind: "ActorSetPos" }),
    input(2, 20, { actorId: "__proto__", heading: 0, kind: "ActorSetPos" }),
    input(2, 20, { durationMs: 1000, id: "15A8", kind: "GainsEffect", targetId: "constructor" }),
    { atMs: 0, event: { id: "D65", kind: "GainsEffect" }, sequence: 2, sourceId: "fixture" },
    input(3, 10, { kind: "tick" }),
    input(2, 0, { kind: "tick" }),
    { ...input(2, 20, { kind: "tick" }), sourceId: "other" },
    { ...input(2, 20, { kind: "tick" }), extra: true },
  ])("fails closed for malformed or discontinuous input %#", (raw) => {
    const first = pilot.step(
        pilot.create(initial),
        [delayed],
        initial,
        input(1, 10, { id: "A", kind: "timelineCue" }),
      ),
      rejected = pilot.step(first, [delayed], initial, raw);
    expect(rejected.halted).toBe(true);
    expect(rejected.tasks).toEqual([]);
    expect(rejected.alerts).toEqual({});
  });

  it("explains unmatched, condition-false and guard-false execution", () => {
    const rules: readonly Rule<typeof initial>[] = [
        { id: "unmatched", on: { id: "B" } },
        { condition: () => false, id: "condition", on: { id: "A" } },
        { guard: () => false, id: "guard", on: { id: "A" } },
      ],
      frame = pilot.step(
        pilot.create(initial),
        rules,
        initial,
        input(1, 0, { id: "A", kind: "timelineCue" }),
      );
    expect(frame.trace.map((entry) => entry.stage)).toEqual([
      "unmatched",
      "condition-false",
      "preRun",
      "scheduled",
      "guard-false",
    ]);
  });

  it("reports missing, duplicate, foreign, unknown-slot and capacity assignment failures", () => {
    expect(
      pilot.assignments(
        ["A", "B"],
        [
          { player: "A", slot: "north" },
          { player: "B", slot: "south" },
        ],
        { north: 1, south: 1 },
      ),
    ).toEqual([]);
    const errors = pilot.assignments(
      ["A", "B"],
      [
        { player: "A", slot: "north" },
        { player: "A", slot: "north" },
        { player: "C", slot: "unknown" },
      ],
      { north: 1, south: 1 },
    );
    expect(errors).toEqual(
      expect.arrayContaining([
        "A: expected one assignment, got 2",
        "B: expected one assignment, got 0",
        "C: outside roster",
        "unknown: unknown slot",
        "north: expected 1 occupants",
        "south: expected 1 occupants",
      ]),
    );
  });
});

it("rejects a malformed output batch before committing continuation state", () => {
  const broken: Rule<typeof initial> = {
      ...delayed,
      resolve: () => ({
        alerts: [
          { id: "valid", messageKey: "valid" },
          { id: "invalid", messageKey: "invalid", values: { amount: Number.NaN } },
        ],
      }),
    },
    [collected, failed] = pilot
      .run({ initial, rules: [broken] }, [
        { atMs: 0, event: { id: "A", kind: "timelineCue" } },
        { atMs: 100, event: { kind: "tick" } },
      ])
      .slice(1);
  expect(collected?.data.count).toBe(1);
  expect(failed?.data.count).toBe(1);
  expect(failed?.changes).toEqual([]);
  expect(failed?.alerts).toEqual({});
  expect(failed?.trace).toContainEqual(
    expect.objectContaining({ ruleId: "collect", stage: "error" }),
  );
});

it("lets a rule require an effect parameter without invalidating other rules", () => {
  const effect: Event = { durationMs: 1000, id: "808", kind: "GainsEffect", targetId: "P" },
    rules: Rule<typeof initial>[] = [
      {
        id: "variant",
        on: { count: "460", id: "808", kind: "GainsEffect" },
        preRun: (data) => {
          data.count += 10;
        },
      },
      {
        id: "generic",
        on: { kind: "GainsEffect" },
        preRun: (data) => {
          data.count += 1;
        },
      },
    ],
    missing = pilot.step(pilot.create(initial, "fixture"), rules, initial, input(1, 0, effect)),
    present = pilot.step(missing, rules, initial, input(2, 1, { ...effect, count: "460" }));
  expect(missing).toMatchObject({ data: { count: 1 }, halted: false });
  expect(present.data.count).toBe(12);
});

it("keeps queued work distinct when rule IDs and keys contain separators", () => {
  const rules: Rule<typeof initial>[] = [
      {
        delayMs: 10,
        id: "owner/part",
        key: () => "tail",
        on: { kind: "timelineCue" },
        resolve: () => ({ alerts: [{ id: "first", messageKey: "first" }] }),
      },
      {
        delayMs: 10,
        id: "owner",
        key: () => "part/tail",
        on: { kind: "timelineCue" },
        resolve: () => ({ alerts: [{ id: "second", messageKey: "second" }] }),
      },
    ],
    started = pilot.step(
      pilot.create(initial, "fixture"),
      rules,
      initial,
      input(1, 0, { eventId: "cue", kind: "timelineCue" }),
    ),
    finished = pilot.step(started, rules, initial, input(2, 10, { kind: "tick" }));
  expect(started.tasks).toHaveLength(2);
  expect(finished.changes.map(({ id }) => id)).toEqual(["first", "second"]);
});

it("rejects duplicate rule IDs before admitting any queued work", () => {
  const frame = pilot.create(initial, "fixture"),
    rules: Rule<typeof initial>[] = [
      { ...delayed, on: { kind: "timelineCue" } },
      { ...delayed, on: { kind: "GainsEffect" } },
    ];
  expect(() =>
    pilot.step(frame, rules, initial, input(1, 0, { eventId: "cue", kind: "timelineCue" })),
  ).toThrow("Duplicate pilot rule ID: collect");
  expect(frame.tasks).toEqual([]);
  expect(frame.data).toEqual(initial);
});

it("rejects invalid suppression before collecting without blocking other rules", () => {
  const invalid = { ...delayed, id: "invalid", suppressMs: Number.NaN },
    frame = pilot.step(
      pilot.create(initial, "fixture"),
      [invalid, delayed],
      initial,
      input(1, 0, { eventId: "cue", kind: "timelineCue" }),
    );
  expect(frame.data.count).toBe(1);
  expect(frame.tasks.map(({ ruleId }) => ruleId)).toEqual(["collect"]);
  expect(frame.trace).toContainEqual(
    expect.objectContaining({ detail: "Invalid suppressMs", ruleId: "invalid", stage: "error" }),
  );
});

it("preserves valid collection and pending work when a key callback returns null", () => {
  const rule: Rule<typeof initial> = { ...delayed, policy: "replace" },
    event: Event = { eventId: "cue", kind: "timelineCue" };
  // Simulate an author callback that violates its TypeScript return contract.
  Object.defineProperty(rule, "key", {
    value: ({ nowMs }: { nowMs: number }) => {
      if (nowMs === 0) {
        return "default";
      }
      return null;
    },
  });
  const first = pilot.step(pilot.create(initial, "fixture"), [rule], initial, input(1, 0, event)),
    next = pilot.step(first, [rule], initial, input(2, 1, event));
  expect(next.data.count).toBe(2);
  expect(next.tasks).toEqual(first.tasks);
  expect(next.trace).toContainEqual(expect.objectContaining({ ruleId: "collect", stage: "error" }));
});
