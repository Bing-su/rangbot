import { array, assert, constantFrom, integer, property } from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineRuntime as runtime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const read = (body: string) =>
    timelineDocument.read(`timeline 2 "Test" {
${body}
}`),
  signal = (id: string) => ({ fields: { id }, kind: "Ability" }),
  advance = (frame: ReturnType<typeof runtime.create>, atMs: number, ...ids: string[]) =>
    runtime.step(frame, { atMs, kind: "advance", signals: ids.map(signal) }),
  source = `start "Ability" id="START"
wipe "Ability" id="WIPE"
finish "Ability" id="FINISH"
boss-complete "Ability" id="DONE"
event "root" 10 name="Root"
phase one {
    step main {
        enter "Ability" id="START"
        event zero 0 name="Zero"
        event first 2 name="First" visible=#false {
            sync 2 "Ability" id="SYNC" before=1 after=2
        }
        event skipped 3 name="Skipped"
        event second 4 name="Second" {
            sync 4 "Ability" id="FORWARD" before=2 after=2
        }
    }
}
phase two {
    step main {
        enter "Ability" id="NEXT" from="one/main" at=4 before=0 after=1
        event next 0 name="Next"
    }
}
`;

describe("structured timeline clocks", () => {
  it("requires start, emits zero-offset events, and preserves immutable frames", () => {
    const idle = runtime.create(read(source)),
      unchanged = advance(idle, 0, "NEXT"),
      started = advance(unchanged, 100, "START");
    expect(unchanged.running).toBe(false);
    expect(started.cues.map((cue) => cue.eventId)).toEqual(["one/main/zero"]);
    expect(idle.scopes).toEqual([]);
    expect(Object.isFrozen(started)).toBe(true);
    expect(advance(started, 100).cues).toEqual([]);
  });

  it("synchronizes hidden events without repeating processed occurrences", () => {
    const started = advance(runtime.create(read(source)), 0, "START"),
      synchronized = advance(started, 3000, "SYNC"),
      backward = advance(synchronized, 3500, "SYNC");
    expect(synchronized.cues.map((cue) => cue.eventId)).toEqual(["one/main/first"]);
    expect(backward.cues).toEqual([]);
    expect(advance(backward, 4500).cues.map((cue) => cue.eventId)).toEqual(["one/main/skipped"]);
  });

  it("records forward-crossed occurrences as skipped and emits the destination once", () => {
    const started = advance(runtime.create(read(source)), 0, "START"),
      jumped = advance(started, 2000, "FORWARD");
    expect(jumped.cues.map((cue) => cue.eventId)).toEqual(["one/main/second"]);
    expect(jumped.diagnostics.filter((item) => item.kind === "skipped")).toHaveLength(2);
    expect(advance(jumped, 4000).cues).toEqual([]);
  });

  it("cancels equal-time phase work before delivery and keeps the fight clock", () => {
    const started = advance(runtime.create(read(source)), 0, "START"),
      next = advance(started, 4000, "NEXT"),
      complete = advance(next, 5000, "DONE");
    expect(next.phaseId).toBe("two/main");
    expect(next.cues.map((cue) => cue.eventId)).toEqual([
      "one/main/first",
      "one/main/skipped",
      "two/main/next",
    ]);
    expect(next.cancelledScopes).toHaveLength(1);
    expect(complete.running).toBe(true);
    expect(complete.phaseId).toBeUndefined();
    expect(advance(complete, 10_000).cues.map((cue) => cue.eventId)).toEqual(["root"]);
  });

  it.each(["WIPE", "FINISH"])("clears all work on %s and gives a new pull new identities", (id) => {
    const started = advance(runtime.create(read(source)), 0, "START"),
      stopped = advance(started, 2000, id),
      restarted = advance(stopped, 3000, "START");
    expect(stopped.running).toBe(false);
    expect(stopped.cues).toEqual([]);
    expect(stopped.occurrences).toEqual([]);
    expect(restarted.cues[0]?.occurrenceId).not.toBe(started.cues[0]?.occurrenceId);
  });

  it("delivers each deadline once regardless of tick spacing, including equal-time ticks", () => {
    const document = read(`start "Ability" id="START"
event "one" 1 name="One"
event "two" 2 name="Two"
event "three" 3 name="Three"
`);
    assert(
      property(
        integer({ min: 0, max: 60_000 }),
        array(integer({ min: 0, max: 4000 }), { maxLength: 16 }),
        (startMs, intervals) => {
          const started = advance(runtime.create(document), startMs, "START"),
            original = structuredClone(started),
            cues = [];
          let current = started;
          for (const interval of [...intervals, 3000]) {
            current = advance(current, current.atMs + interval);
            cues.push(...current.cues);
          }
          expect(cues.map((cue) => [cue.eventId, cue.dueMs])).toEqual([
            ["one", startMs + 1000],
            ["two", startMs + 2000],
            ["three", startMs + 3000],
          ]);
          expect(new Set(cues.map((cue) => cue.occurrenceId)).size).toBe(3);
          expect(started).toStrictEqual(original);
        },
      ),
      { numRuns: 100, examples: [[0, [0, 1000, 0, 1000, 1000, 0]]] },
    );
  });

  it("cancels pending deadlines through their exact due time and rearms a new pull", () => {
    const document = read(`start "Ability" id="START"
event "hit" 10 name="Hit"
`);
    assert(
      property(
        constantFrom("reset", "sourceLost"),
        integer({ min: 0, max: 10_000 }),
        (kind, atMs) => {
          const started = advance(runtime.create(document), 0, "START"),
            stopped = runtime.step(started, { atMs, kind }),
            idle = advance(stopped, 20_000),
            restarted = advance(idle, 20_000, "START"),
            due = advance(restarted, 30_000);
          expect(stopped.scopes).toEqual([]);
          expect(stopped.cues).toEqual([]);
          expect(idle.cues).toEqual([]);
          expect(due.cues.map((cue) => cue.eventId)).toEqual(["hit"]);
          expect(due.cues[0]?.occurrenceId).not.toBe(started.occurrences[0]?.id);
        },
      ),
      {
        numRuns: 100,
        examples: [
          ["reset", 0],
          ["reset", 10_000],
          ["sourceLost", 10_000],
        ],
      },
    );
  });

  it("rejects ambiguous phase transitions rather than choosing source order", () => {
    const document = read(
        `start "Ability" id="START"
phase one {
    step main {
        enter "Ability" id="START"
    }
}
phase two {
    step main {
        enter "Ability" id="START"
    }
}
`,
      ),
      frame = advance(runtime.create(document), 0, "START");
    expect(frame.phaseId).toBeUndefined();
    expect(frame.diagnostics).toEqual([{ id: "phase", kind: "ambiguous" }]);
  });

  it("applies lifecycle priority and never reuses a control signal for event sync", () => {
    const document = read(
        `start "Ability" id="START"
wipe "Ability" id="START"
event "event" 2 name="Event" {
    sync 2 "Ability" id="START"
}
`,
      ),
      frame = advance(runtime.create(document), 0, "START");
    expect(frame.running).toBe(false);
    expect(frame.cues).toEqual([]);
  });

  it("compares precise relative times without rounding and deduplicates identical syncs", () => {
    const document = read(
        `start "Ability" id="START"
event "one" 2 name="One" {
    sync 2 "Ability" id="SYNC" before=1 after=1
}
event "two" 2 name="Two" {
    sync 2 "Ability" id="SYNC" before=1 after=1
}
`,
      ),
      started = advance(runtime.create(document), 10.25, "START"),
      outside = advance(started, 1009.25, "SYNC"),
      edge = advance(outside, 1010.25, "SYNC");
    expect(outside.cues).toEqual([]);
    expect(edge.diagnostics).toEqual([]);
    expect(edge.cues.map((cue) => cue.dueMs)).toEqual([1010.25, 1010.25]);
  });

  it.each([
    [999.75, 0],
    [1000, -1000],
    [2999.75, 999.75],
    [3000, 0],
  ])("uses exact half-open sync bounds at %s", (atMs, originMs) => {
    const document = read(
        `start "Ability" id="START"
event "hit" 2 name="Hit" {
    sync 2 "Ability" id="SYNC" before=1 after=1
}
`,
      ),
      started = advance(runtime.create(document), 0, "START"),
      corrected = advance(started, atMs, "SYNC");
    expect(corrected.clocks[0]?.originMs).toBe(originMs);
  });

  it("selects the earliest ending sync window when one clock has multiple destinations", () => {
    const document = read(
        `start "Ability" id="START"
event "one" 2 name="One" {
    sync 2 "Ability" id="SYNC"
}
event "two" 3 name="Two" {
    sync 3 "Ability" id="SYNC"
}
`,
      ),
      started = advance(runtime.create(document), 0, "START"),
      ambiguous = advance(started, 1000, "SYNC");
    expect(ambiguous.clocks[0]?.originMs).toBe(-1000);
    expect(ambiguous.diagnostics).toEqual([]);
  });

  it.each([
    [
      `event "one" 2 name="One" {
    sync 2 "Ability" id="SYNC" before=2 after=2
}
event "two" 3 name="Two" {
    sync 3 "Ability" id="SYNC" before=3 after=0.1
}
`,
      2500,
      -500,
    ],
    [
      `event "two" 3 name="Two" {
    sync 3 "Ability" id="SYNC" before=3 after=1
}
event "one" 2 name="One" {
    sync 2 "Ability" id="SYNC" before=2 after=2
}
`,
      2200,
      -800,
    ],
    [
      `event "one" 2 name="One" {
    sync 2 "Ability" id="SYNC" before=2 after=1.1
}
event "two" 3 name="Two" {
    sync 3 "Ability" id="SYNC" before=3 after=2
}
`,
      2800,
      800,
    ],
  ])(
    "uses window end and declaration order rather than nearest event: %s",
    (body, atMs, originMs) => {
      const started = advance(
          runtime.create(read(`start "Ability" id="START"\n${body}`)),
          0,
          "START",
        ),
        corrected = advance(started, atMs, "SYNC");
      expect(corrected.clocks[0]?.originMs).toBe(originMs);
      expect(corrected.diagnostics).toEqual([]);
    },
  );

  it("requires exact literal fields and whole-field regex matches without inherited values", () => {
    const document = read(`start "Ability" {
    regex "id" "A[0-9]+"
    field "source" "Boss"
}
`),
      initial = runtime.create(document),
      send = (fields: Record<string, string>) =>
        runtime.step(initial, { atMs: 0, kind: "advance", signals: [{ fields, kind: "Ability" }] });
    expect(send({ id: "A12", source: "Boss" }).running).toBe(true);
    expect(send({ id: "A12X", source: "Boss" }).running).toBe(false);
    expect(send({ id: "A12" }).running).toBe(false);
    expect(send({ id: "A12", source: "boss" }).running).toBe(false);
  });

  it("validates external observations and rejects regressing time without changing state", () => {
    const frame = advance(runtime.create(read(source)), 100, "START");
    expect(() => advance(frame, 99)).toThrow("regress");
    expect(() => advance(frame, Number.NaN)).toThrow(
      "Invalid input: expected number, received NaN",
    );
    expect(() => runtime.step(frame, { atMs: 200, kind: "advance", signals: [{}] })).toThrow(
      "Invalid input: expected record, received undefined",
    );
    expect(frame.atMs).toBe(100);
  });

  it("ignores repeated start and active-phase enter signals", () => {
    const started = advance(runtime.create(read(source)), 0, "START"),
      repeated = advance(started, 1000, "START");
    expect(repeated.generation).toBe(started.generation);
    expect(repeated.clocks).toEqual(started.clocks);
    expect(repeated.cues).toEqual([]);
  });

  it("delivers overdue deadlines in time order before later control", () => {
    const started = advance(runtime.create(read(source)), 0, "START"),
      late = advance(started, 11_000, "FINISH");
    expect(late.cues.map((cue) => cue.eventId)).toEqual([
      "one/main/first",
      "one/main/skipped",
      "one/main/second",
      "root",
    ]);
    expect(late.running).toBe(false);
  });

  it("combines boss completion and phase entry using the previous phase's window", () => {
    const document = read(
        `start "Ability" id="START"
boss-complete "Ability" id="NEXT"
phase one {
    step main {
        enter "Ability" id="START"
    }
}
phase two {
    step main {
        enter "Ability" id="NEXT" from="one/main" at=2 before=0 after=0.1
        event next 0 name="Next"
    }
}
`,
      ),
      started = advance(runtime.create(document), 0, "START"),
      next = advance(started, 2000, "NEXT");
    expect(next.phaseId).toBe("two/main");
    expect(next.cues.map((cue) => cue.eventId)).toEqual(["two/main/next"]);
  });

  it("keeps root cancellation ownership distinct when wipe and restart share one batch", () => {
    const document = read(`start "Ability" id="START"
wipe "Ability" id="WIPE"
event "root-zero" 0 name="Root zero"
`),
      started = advance(runtime.create(document), 0, "START"),
      restarted = advance(started, 1000, "WIPE", "START");
    expect(restarted.cues[0]?.scopeId).not.toBe(started.cues[0]?.scopeId);
    expect(restarted.cancelledScopes.map((owner) => owner.id)).toContain(started.cues[0]?.scopeId);
    expect(restarted.cancelledScopes.map((owner) => owner.id)).not.toContain(
      restarted.cues[0]?.scopeId,
    );
    expect(restarted.cancelledScopes.map((owner) => owner.atMs)).toEqual([1000]);
    expect(restarted.cleared).toBe(true);
  });

  it("rejects unsafe predicted time arithmetic without changing the previous frame", () => {
    const frame = runtime.create(read(source));
    expect(() => advance(frame, Number.MAX_SAFE_INTEGER - 5000, "START")).toThrow("safe");
    expect(frame.running).toBe(false);
  });
});
