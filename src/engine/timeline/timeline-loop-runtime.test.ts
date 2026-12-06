import example from "$project/tests/fixtures/timeline-authoring/timeline.kdl?raw";
import parentSyncTimeline from "$project/tests/fixtures/timeline-contract/parent-sync-deadline.kdl?raw";
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineRuntime as runtime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const advance = (frame: ReturnType<typeof runtime.create>, atMs: number, ...ids: string[]) =>
    runtime.step(frame, {
      atMs,
      kind: "advance",
      signals: ids.map((id) => ({ fields: { id }, kind: "Ability" })),
    }),
  loop = `loop "cycle" start=2 every=5 {
until "Ability" id="EXIT" at=12 before=10.1 after=2
event "pulse" 1 name="Pulse" { sync 1 "Ability" id="PULSE" before=1 after=1; }
}`,
  read = (body = loop) =>
    timelineDocument.read(`timeline 2 "Loops" {
start "Ability" id="START"
event "root" 10 name="Root"
	phase one {step main {
enter "Ability" id="START"
${body}
		}
	}
	phase two {step main {
enter "Ability" id="NEXT"
event next 0 name="Next"
		}
	}
}`),
  start = (body = loop) => advance(runtime.create(read(body)), 0, "START");

describe("structured timeline loop execution", () => {
  it("previews a waiting iteration without creating scopes or dispatching cues", () => {
    const initial = start(),
      serialized = JSON.stringify(initial),
      preview = runtime
        .upcoming(initial, 10)
        .find(({ eventId }) => eventId === "one/main/loop/cycle/pulse"),
      active = advance(initial, 2999),
      due = advance(active, 3000);
    expect(preview?.remainingMs).toBe(3000);
    expect(preview?.occurrenceId).toBe(
      due.cues.find(({ eventId }) => eventId === "one/main/loop/cycle/pulse")?.occurrenceId,
    );
    expect(
      runtime.upcoming(active, 10).find(({ eventId }) => eventId === "one/main/loop/cycle/pulse")
        ?.occurrenceId,
    ).toBe(preview?.occurrenceId);
    expect(JSON.stringify(initial)).toBe(serialized);
    expect(
      initial.occurrences.some(({ definition }) => definition.id === "one/main/loop/cycle/pulse"),
    ).toBe(false);
  });

  it("moves next-iteration previews with the running loop's corrected clock", () => {
    const corrected = advance(start(), 2500, "PULSE"),
      preview = runtime
        .upcoming(corrected, 10)
        .find((row) => row.eventId === "one/main/loop/cycle/pulse" && row.remainingMs > 0),
      next = advance(corrected, 7500);
    expect(preview?.remainingMs).toBe(5000);
    expect(preview?.occurrenceId).toBe(
      next.cues.find(({ eventId }) => eventId === "one/main/loop/cycle/pulse")?.occurrenceId,
    );
  });

  it("starts iterations on early opening syncs within the window and count", () => {
    const initial = start(`loop "cycle" start=2 every=5 count=2 {
      event "open" 0 name="Open" { sync "Ability" id="OPEN" before=1 after=1; }
    }`);
    const openingId = "one/main/loop/cycle/open";
    const tooEarly = advance(initial, 999, "OPEN");
    expect(tooEarly.cues.some(({ eventId }) => eventId === openingId)).toBe(false);
    const first = advance(tooEarly, 1500, "OPEN");
    const second = advance(first, 6000, "OPEN");
    const beyondCount = advance(second, 10500, "OPEN");
    const firstCue = first.cues.find(({ eventId }) => eventId === openingId);
    const secondCue = second.cues.find(({ eventId }) => eventId === openingId);
    expect(firstCue).toBeDefined();
    expect(secondCue).toBeDefined();
    expect(secondCue?.occurrenceId).not.toBe(firstCue?.occurrenceId);
    expect(beyondCount.cues.some(({ eventId }) => eventId === openingId)).toBe(false);
  });

  it("does not preview unselected branch alternatives in future loop iterations", () => {
    const frame = start(`loop "cycle" start=2 every=5 {
      branch "route" open=0 close=1 {
        option "left" { when "Ability" id="LEFT"; event "left" 1 name="Left"; }
        option "right" { when "Ability" id="RIGHT"; event "right" 1 name="Right"; }
      }
    }`);
    expect(
      runtime
        .upcoming(frame, 20)
        .some(
          ({ eventId }) =>
            eventId === "one/main/loop/cycle/route/left/left" ||
            eventId === "one/main/loop/cycle/route/right/right",
        ),
    ).toBe(false);
    expect(
      runtime
        .upcoming(advance(frame, 2500), 20)
        .some(
          ({ eventId }) =>
            eventId === "one/main/loop/cycle/route/left/left" ||
            eventId === "one/main/loop/cycle/route/right/right",
        ),
    ).toBe(false);
  });

  it("respects finite counts, visibility and parent cancellation in previews", () => {
    const finite = start(
        'loop "cycle" start=2 every=5 count=1 { event "pulse" 1 name="Pulse"; event "hidden" 2 name="Hidden" visible=#false; }',
      ),
      finished = advance(finite, 4000),
      nextPhase = advance(start(), 1000, "NEXT");
    expect(
      runtime.upcoming(finite, 20).some(({ eventId }) => eventId === "one/main/loop/cycle/hidden"),
    ).toBe(false);
    expect(
      runtime.upcoming(finished, 20).some(({ eventId }) => eventId === "one/main/loop/cycle/pulse"),
    ).toBe(false);
    expect(
      runtime
        .upcoming(nextPhase, 20)
        .some(({ eventId }) => eventId === "one/main/loop/cycle/pulse"),
    ).toBe(false);
    expect(
      runtime
        .upcoming(advance(start(), 1951, "EXIT"), 20)
        .some(({ eventId }) => eventId === "one/main/loop/cycle/pulse"),
    ).toBe(false);
  });

  it("executes the published synthetic example through branch, merge, loop and exit", () => {
    const initial = advance(runtime.create(timelineDocument.read(example)), 0, "A000"),
      selected = advance(initial, 18_000, "B001"),
      merged = advance(selected, 26_000, "B00F"),
      cycle = advance(merged, 30_000, "C000"),
      north = advance(cycle, 40_000, "C101"),
      stack = advance(north, 44_000, "C1FF"),
      next = advance(stack, 49_000),
      exit = advance(next, 59_000, "C0FF"),
      recovery = advance(exit, 61_000);
    expect(
      [selected, merged, cycle, north, stack].map((frame) => frame.cues.map((cue) => cue.eventId)),
    ).toEqual([
      ["opening/main/opening-roar", "opening/main/opening-anchor"],
      [
        "opening/main/cleave-order/left-first/left-cleave",
        "opening/main/cleave-order/left-first/left-stack",
      ],
      ["opening/main/cleave-order/merge/opening-convergence"],
      ["cycle/main/loop/pulse-cycle/loop-pulse"],
      ["cycle/main/loop/pulse-cycle/pulse-order/north/north-spread"],
    ]);
    expect(next.cues.map((cue) => cue.eventId)).toEqual([
      "cycle/main/loop/pulse-cycle/pulse-order/merge/cycle-stack",
      "fight-checkpoint",
      "cycle/main/loop/pulse-cycle/loop-pulse",
    ]);
    expect(next.cues.at(-1)?.occurrenceId).not.toBe(north.cues[0]?.occurrenceId);
    expect(exit.phaseId).toBe("recovery/main");
    expect(recovery.cues.map((cue) => cue.eventId)).toEqual(["recovery/main/cycle-recovery"]);
  });

  it("runs every crossed iteration in chronological order on a sparse tick", () => {
    const frame = advance(start(), 14_000);
    expect(frame.cues.map((cue) => [cue.eventId, cue.dueMs])).toEqual([
      ["one/main/loop/cycle/pulse", 3000],
      ["one/main/loop/cycle/pulse", 8000],
      ["root", 10_000],
      ["one/main/loop/cycle/pulse", 13_000],
    ]);
    expect(new Set(frame.cues.map((cue) => cue.occurrenceId)).size).toBe(4);
    expect(
      frame.occurrences.filter((item) => item.definition.id === "one/main/loop/cycle/pulse"),
    ).toHaveLength(1);
  });

  it("exits before the body starts", () => {
    const early = advance(start(), 1951, "EXIT"),
      recovery = advance(early, 3000);
    expect(early.loops[0]?.status).toBe("exited");
    expect(
      early.occurrences.some((item) => item.definition.id === "one/main/loop/cycle/pulse"),
    ).toBe(false);
    expect(recovery.cues).toEqual([]);
  });

  it("gives phase transition priority over exit and cancels loop work with its parent", () => {
    const document = read(loop.replace('id="EXIT"', 'id="NEXT"')),
      started = advance(runtime.create(document), 0, "START"),
      next = advance(started, 2000, "NEXT"),
      exited = advance(start(), 2000, "EXIT"),
      cancelled = advance(exited, 2500, "NEXT");
    expect(next.loops).toEqual([]);
    expect(next.cues.map((cue) => cue.eventId)).toEqual(["two/main/next"]);
    expect(advance(cancelled, 3000).cues).toEqual([]);
  });

  it("lets a parent sync move a due phase transition before opening another loop", () => {
    const document = timelineDocument.read(parentSyncTimeline);
    const started = advance(runtime.create(document), 0, "A1");
    const corrected = advance(started, 2000, "A2");
    expect(corrected.phaseId).toBe("one/opening");
    expect(corrected.diagnostics).toEqual([]);
    expect(advance(corrected, 2199).phaseId).toBe("one/opening");

    const next = advance(corrected, 2200);
    expect(next.phaseId).toBe("one/next");
    expect(next.cues.map(({ eventId, dueMs }) => ({ eventId, dueMs }))).toEqual([
      { eventId: "one/next/next", dueMs: 2200 },
    ]);
    expect(next.diagnostics).toEqual([]);
  });

  it("corrects iteration and future origins without moving the phase or until window", () => {
    const corrected = advance(start(), 2500, "PULSE"),
      next = advance(corrected, 7500),
      exited = advance(next, 13_999, "EXIT");
    expect(corrected.cues.map((cue) => cue.eventId)).toEqual(["one/main/loop/cycle/pulse"]);
    expect(next.cues.map((cue) => cue.dueMs)).toEqual([7500]);
    expect(exited.loops[0]?.status).toBe("exited");
    expect(exited.clocks.find((item) => item.id === "fight")?.originMs).toBe(0);
  });

  it("reports a missed finite exit window once and continues prediction", () => {
    const missed = advance(start(), 15_000),
      stillRunning = advance(missed, 18_000, "EXIT");
    expect(missed.diagnostics.filter((item) => item.kind === "unresolved")).toHaveLength(1);
    expect(stillRunning.loops[0]?.status).toBe("running");
    expect(stillRunning.diagnostics).toEqual([]);
    expect(stillRunning.cues.map((cue) => cue.eventId)).toEqual(["one/main/loop/cycle/pulse"]);
  });

  it("does not shift running loop origins when its parent phase is corrected", () => {
    const body = `${loop}\nevent "phase-anchor" 6 name="Phase anchor" { sync 6 "Ability" id="PHASE" before=3 after=0; }`,
      corrected = advance(start(body), 4000, "PHASE"),
      next = advance(corrected, 8000);
    expect(
      next.cues
        .filter((cue) => cue.eventId === "one/main/loop/cycle/pulse")
        .map((cue) => cue.dueMs),
    ).toEqual([8000]);
  });

  it("starts at the corrected iteration and skips missing predictions without guessing branch choices", () => {
    const body = `event "anchor" 12 name="Anchor" {
    sync 12 "Ability" id="JUMP" before=12 after=0
}
loop "cycle" start=2 every=5 {
    event "pulse" 0 name="Pulse"
    branch "order" open=1 close=2 {
        option "left" {
            when "Ability" id="LEFT"
        }
        option "right" {
            when "Ability" id="RIGHT"
        }
    }
}
`,
      corrected = advance(start(body), 1000, "JUMP");
    expect(corrected.loops[0]?.iteration).toBe(2);
    expect(corrected.cues.map((cue) => cue.eventId)).toEqual([
      "one/main/anchor",
      "one/main/loop/cycle/pulse",
    ]);
    expect(corrected.diagnostics.filter((item) => item.kind === "skipped")).toHaveLength(2);
    expect(corrected.history.map((item) => item.optionId)).toEqual([undefined, undefined]);
  });

  it("fails closed on simultaneous loop bodies and ambiguous exit watchers", () => {
    const body = `loop "one" start=2 every=5 { until "Ability" id="EXIT" at=1; }
loop "two" start=4 every=5 { until "Ability" id="EXIT" at=1; }`,
      ambiguous = advance(start(body), 1000, "EXIT"),
      conflict = advance(start(body), 4000);
    expect(ambiguous.diagnostics).toEqual([{ id: "loop-exit", kind: "ambiguous" }]);
    expect(advance(ambiguous, 4000).loops).toEqual([]);
    expect(conflict.loops).toEqual([]);
    expect(conflict.timelineError?.kind).toBe("violation");
    expect(conflict.diagnostics.map((item) => item.kind)).toEqual(["violation"]);
  });

  it("cancels option-owned loops on merge", () => {
    const body = `branch "order" open=0 close=1 {
option "left" { when "Ability" id="LEFT"; ${loop} }
option "right" { when "Ability" id="RIGHT"; }
merge { when "Ability" id="MERGE"; }
}`,
      selected = advance(start(body), 0, "LEFT"),
      merged = advance(selected, 3000, "MERGE");
    expect(merged.loops).toEqual([]);
    expect(merged.cues).toEqual([]);
    expect(advance(merged, 8000).cues).toEqual([]);
  });

  it("bounds replay work and rolls back an oversized advance", () => {
    const frame = start('loop "fast" start=0 every=0.1 { event "pulse" 0 name="Pulse"; }');
    expect(() => advance(frame, 2_000_000)).toThrow("10000 transitions");
    expect(frame.atMs).toBe(0);
    expect(frame.loops[0]?.iteration).toBe(0);
  });

  it("does not choose between an exit and an unrelated branch control", () => {
    const body = `${loop}\nbranch "order" open=1 close=4 {
option "left" { when "Ability" id="EXIT"; }
option "right" { when "Ability" id="RIGHT"; }
}`,
      frame = advance(start(body), 2500, "EXIT");
    expect(frame.loops).toEqual([]);
    expect(frame.branches).toEqual([]);
    expect(frame.diagnostics).toEqual([{ id: "loop-exit", kind: "ambiguous" }]);
  });

  it.each([
    [1049, 2049],
    [1051, 2051],
  ])("starts an option's zero-offset loop at original precision %s", (selectedAtMs, nextAtMs) => {
    const body = `branch "order" open=0 close=3 {
option "left" { when "Ability" id="LEFT"; loop "zero" start=0 every=1 { event "pulse" 0 name="Pulse"; }; }
option "right" { when "Ability" id="RIGHT"; }
}`,
      selected = advance(start(body), selectedAtMs, "LEFT"),
      next = advance(selected, nextAtMs);
    expect(
      selected.cues
        .filter((cue) => cue.eventId === "one/main/order/left/loop/zero/pulse")
        .map((cue) => cue.atMs),
    ).toEqual([selectedAtMs]);
    expect(
      next.cues
        .filter((cue) => cue.eventId === "one/main/order/left/loop/zero/pulse")
        .map((cue) => cue.atMs),
    ).toEqual([nextAtMs]);
    expect(selected.diagnostics).toEqual([]);
  });

  it("applies a same-timestamp parent sync before starting an option-owned zero loop", () => {
    const body = `event "anchor" 0 name="Anchor" {
    sync 0 "Ability" id="SYNC" before=0 after=3
}
branch "order" open=0 close=3 {
    option "left" {
        when "Ability" id="LEFT"
        event "zero" 0 name="Zero"
        loop "loop" start=0 every=1 {
            event "pulse" 0 name="Pulse"
        }
    }
    option "right" {
        when "Ability" id="RIGHT"
    }
}
`,
      selected = advance(start(body), 1051, "LEFT", "SYNC"),
      next = advance(selected, 2151);
    expect(selected.cues).toEqual([]);
    expect(next.cues.map((cue) => cue.eventId)).toEqual([
      "one/main/order/left/zero",
      "one/main/order/left/loop/loop/pulse",
    ]);
    expect(next.cues.map((cue) => cue.atMs)).toEqual([2102, 2102]);
  });
});
