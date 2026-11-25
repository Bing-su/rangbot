import example from "$project/tests/fixtures/timeline-authoring/timeline.kdl?raw";
import { bindings } from "$project/tests/fixtures/timeline-authoring/trigger-bindings";
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";
import { timelineRuntime as runtime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(example),
  scheduling = bindings.map(({ id, on: { beforeMs, ...on } }) => ({ beforeMs, id, on })),
  advance = (frame: ReturnType<typeof runtime.create>, atMs: number, ...ids: string[]) =>
    runtime.step(frame, {
      atMs,
      kind: "advance",
      signals: ids.map((id) => ({ fields: { id }, kind: "Ability" })),
    }),
  start = () => advance(runtime.create(document, scheduling), 0, "A000");

describe("timeline cue bindings", () => {
  it("restores future rows after a backward correction without repeating their cues", () => {
    const source = timelineDocument.read(`timeline 2 "Late correction" {
      start Ability id="START"
      sync 0 Ability id="SYNC" before=0 after=10
      event hit 1 name="Hit"
    }`);
    const initial = advance(
      runtime.create(source, [
        { beforeMs: 500, id: "warn", on: { eventId: "hit", kind: "timelineCue" } },
      ]),
      0,
      "START",
    );
    const elapsed = advance(initial, 5000);
    const corrected = advance(elapsed, 5500, "SYNC");
    expect(elapsed.cues.map((cue) => cue.bindingId)).toEqual(["warn", undefined]);
    expect(runtime.upcoming(corrected, 10)).toMatchObject([{ eventId: "hit", remainingMs: 1000 }]);
    expect(corrected.cues).toEqual([]);
    expect(advance(corrected, 6500).cues).toEqual([]);
  });

  it("executes the published lead points with stable binding and occurrence ownership", () => {
    const warning = advance(start(), 5000),
      roar = advance(warning, 8000, "A001");
    expect(warning.cues).toMatchObject([
      {
        atMs: 5000,
        beforeMs: 3000,
        bindingId: "opening-roar-warning",
        dueMs: 5000,
        eventDueMs: 8000,
        eventId: "opening/main/opening-roar",
      },
    ]);
    expect(roar.cues).toHaveLength(1);
    expect(roar.cues[0]?.occurrenceId).toBe(warning.cues[0]?.occurrenceId);
    expect(roar.cues[0]?.bindingId).toBeUndefined();
  });

  it("emits a hidden-event binding without displaying a row", () => {
    const frame = advance(start(), 12_000);
    expect(frame.cues.filter((cue) => cue.eventId === "opening/main/opening-anchor")).toHaveLength(
      2,
    );
    expect(
      runtime.upcoming(frame, 50).some((row) => row.eventId === "opening/main/opening-anchor"),
    ).toBe(false);
  });

  it("rearms bindings by loop occurrence and preserves root work across phase changes", () => {
    const selected = advance(start(), 18_000, "B001"),
      next = advance(selected, 30_000, "C000"),
      loop = advance(next, 49_000),
      pulses = loop.cues.filter((cue) => cue.bindingId === "pulse-warning");
    expect(pulses.map((cue) => cue.dueMs)).toEqual([36_000, 48_000]);
    expect(pulses[0]?.occurrenceId).not.toBe(pulses[1]?.occurrenceId);
    expect(loop.cues.some((cue) => cue.eventId === "fight-checkpoint")).toBe(true);
  });

  it("keeps corrections from repeating a warning and skips only crossed pending lead points", () => {
    const source = timelineDocument.read(
        `timeline 2 "Corrections" {
    start "Ability" id="START"
    event "hit" 4 name="Hit" {
        sync 4 "Ability" id="SYNC" before=4 after=4
    }
}
`,
      ),
      initial = advance(
        runtime.create(source, [
          { beforeMs: 1000, id: "warn", on: { eventId: "hit", kind: "timelineCue" } },
        ]),
        0,
        "START",
      ),
      jumped = advance(initial, 2000, "SYNC"),
      backward = advance(jumped, 3000, "SYNC");
    expect(jumped.cues.map((cue) => cue.bindingId)).toEqual([undefined]);
    expect(jumped.diagnostics.filter((item) => item.kind === "skipped")).toHaveLength(1);
    expect(advance(backward, 5000).cues).toEqual([]);
  });

  it("cancels bindings at phase closure before equal-time delivery", () => {
    const source = timelineDocument.read(
        `timeline 2 "Cancellation" {
    start "Ability" id="START"
    phase one {
        step main {
            enter "Ability" id="START"
            event hit 4 name="Hit"
        }
    }
    phase two {
        step main {
            enter "Ability" id="NEXT"
        }
    }
}
`,
      ),
      initial = advance(
        runtime.create(source, [
          { beforeMs: 1000, id: "warn", on: { eventId: "one/main/hit", kind: "timelineCue" } },
        ]),
        0,
        "START",
      ),
      frame = advance(initial, 3000, "NEXT");
    expect(frame.cues).toEqual([]);
    expect(frame.cancelledScopes).toHaveLength(1);
  });

  it("checks inactive options and rejects unknown, duplicated and impossible bindings", () => {
    const valid = {
      beforeMs: 1000,
      id: "warning",
      on: { eventId: "opening/main/cleave-order/right-first/right-cleave", kind: "timelineCue" },
    };
    expect(() => runtime.create(document, [valid, valid])).toThrow("Duplicate");
    expect(() =>
      runtime.create(document, [{ ...valid, on: { eventId: "missing", kind: "timelineCue" } }]),
    ).toThrow("Unknown");
    expect(() => runtime.create(document, [{ ...valid, beforeMs: 4000 }])).toThrow(
      "precedes scope",
    );
    expect(() =>
      runtime.create(document, [{ ...valid, on: { eventId: [], kind: "timelineCue" } }]),
    ).toThrow("Invalid input");
    expect(() => runtime.create(document, [{ ...valid, beforeMs: -1 }])).toThrow(
      "Too small: expected number to be >=0",
    );
    expect(() => runtime.create(document, [{ ...valid, alert: {} }])).toThrow(
      /Unrecognized key:.*alert/,
    );
  });

  it("preserves displayed duration without allowing presentation to advance execution", () => {
    const frame = advance(start(), 8500),
      before = JSON.stringify(frame),
      rows = runtime.upcoming(frame, 10),
      roar = rows.find((row) => row.eventId === "opening/main/opening-roar");
    expect(roar).toMatchObject({ active: true, progress: 0.5, remainingMs: 500 });
    expect(JSON.stringify(frame)).toBe(before);
    expect(runtime.upcoming(frame, 0)).toEqual([]);
    expect(() => runtime.upcoming(frame, -1)).toThrow("Too small: expected number to be >=0");
  });

  it("walks every definition including option-owned loops and later phases", () => {
    const source = timelineDocument.read(
      `timeline 2 "Nested definitions" {
    phase one {
        step main {
            enter "Ability" id="START"
            branch branch open=0 close=1 {
                option left {
                    when "Ability" id="LEFT"
                    loop loop start=0 every=5 {
                        until "Ability" id="EXIT" at=1
                        event body 1 name="Body"
                    }
                }
                option right {
                    when "Ability" id="RIGHT"
                    event alternative 1 name="Alternative"
                }
                merge {
                    when "Ability" id="MERGE"
                    event merge 1 name="Merge"
                }
            }
        }
    }
    phase next {
        step main {
            enter "Ability" id="EXIT" from="one/main"
            event exit 1 name="Exit"
        }
    }
}
`,
    );
    expect(timelinePlan.definitions(source).map((event) => event.id)).toEqual([
      "one/main/branch/left/loop/loop/body",
      "one/main/branch/right/alternative",
      "one/main/branch/merge/merge",
      "next/main/exit",
    ]);
  });
});
