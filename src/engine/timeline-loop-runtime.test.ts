/* oxlint-disable max-statements -- Keep full-loop conformance traces and assertions together. */
import { describe, expect, it } from "vite-plus/test";

import example from "../../docs/examples/timeline-authoring/timeline.kdl?raw";
import timelineDocument from "./timeline-document";
import runtime from "./timeline-runtime";

const advance = (frame: ReturnType<typeof runtime.create>, atMs: number, ...ids: string[]) =>
    runtime.step(frame, {
      atMs,
      kind: "advance",
      signals: ids.map((id) => ({ fields: { id }, kind: "Ability" })),
    }),
  loop = `loop "cycle" start=2 every=5 {
until "Ability" id="EXIT" at=12 before=10 after=2
event "pulse" 1 name="Pulse" { sync 1 "Ability" id="PULSE" before=1 after=1; }
on-exit { event "recovery" 1 name="Recovery"; }
}`,
  read = (body = loop) =>
    timelineDocument.read(`timeline 1 "Loops" {
start "Ability" id="START"
event "root" 10 name="Root"
phase "one" {
enter "Ability" id="START"
${body}
}
phase "two" {
enter "Ability" id="NEXT"
event "next" 0 name="Next"
}
}`),
  start = (body = loop) => advance(runtime.create(read(body)), 0, "START");

describe("structured timeline loop execution", () => {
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
    expect(selected.cues.map((cue) => cue.eventId)).toEqual(["opening-roar", "opening-anchor"]);
    expect(merged.cues.map((cue) => cue.eventId)).toEqual(["left-cleave", "left-stack"]);
    expect(cycle.cues.map((cue) => cue.eventId)).toEqual(["opening-convergence"]);
    expect(north.cues.map((cue) => cue.eventId)).toEqual(["loop-pulse"]);
    expect(stack.cues.map((cue) => cue.eventId)).toEqual(["north-spread"]);
    expect(next.cues.map((cue) => cue.eventId)).toEqual([
      "cycle-stack",
      "fight-checkpoint",
      "loop-pulse",
    ]);
    expect(next.cues.at(-1)?.occurrenceId).not.toBe(north.cues[0]?.occurrenceId);
    expect(exit.loops[0]?.status).toBe("exited");
    expect(recovery.cues.map((cue) => cue.eventId)).toEqual(["cycle-recovery"]);
  });

  it("runs every crossed iteration in chronological order on a sparse tick", () => {
    const frame = advance(start(), 14_000);
    expect(frame.cues.map((cue) => [cue.eventId, cue.dueMs])).toEqual([
      ["pulse", 3000],
      ["pulse", 8000],
      ["root", 10_000],
      ["pulse", 13_000],
    ]);
    expect(new Set(frame.cues.map((cue) => cue.occurrenceId)).size).toBe(4);
    expect(frame.occurrences.filter((item) => item.definition.id === "pulse")).toHaveLength(1);
  });

  it("exits before the body starts and bases on-exit on the phase clock", () => {
    const early = advance(start(), 1951, "EXIT"),
      recovery = advance(early, 3000);
    expect(early.loops[0]?.status).toBe("exited");
    expect(early.occurrences.some((item) => item.definition.id === "pulse")).toBe(false);
    expect(recovery.cues.map((cue) => cue.eventId)).toEqual(["recovery"]);
    expect(recovery.cues[0]?.dueMs).toBe(3000);
  });

  it("gives phase transition priority over exit and cancels on-exit work with its parent", () => {
    const document = read(loop.replace('id="EXIT"', 'id="NEXT"')),
      started = advance(runtime.create(document), 0, "START"),
      next = advance(started, 2000, "NEXT"),
      exited = advance(start(), 2000, "EXIT"),
      cancelled = advance(exited, 2500, "NEXT");
    expect(next.loops).toEqual([]);
    expect(next.cues.map((cue) => cue.eventId)).toEqual(["next"]);
    expect(advance(cancelled, 3000).cues).toEqual([]);
  });

  it("corrects iteration and future origins without moving the phase or until window", () => {
    const corrected = advance(start(), 2500, "PULSE"),
      next = advance(corrected, 7500),
      exited = advance(next, 14_000, "EXIT");
    expect(corrected.cues.map((cue) => cue.eventId)).toEqual(["pulse"]);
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
    expect(stillRunning.cues.map((cue) => cue.eventId)).toEqual(["pulse"]);
  });

  it("does not shift running loop origins when its parent phase is corrected", () => {
    const body = `${loop}\nevent "phase-anchor" 6 name="Phase anchor" { sync 6 "Ability" id="PHASE" before=3 after=0; }`,
      corrected = advance(start(body), 4000, "PHASE"),
      next = advance(corrected, 8000);
    expect(next.cues.filter((cue) => cue.eventId === "pulse").map((cue) => cue.dueMs)).toEqual([
      8000,
    ]);
  });

  it("starts at the corrected iteration and skips missing predictions without guessing branch choices", () => {
    const body = `event "anchor" 12 name="Anchor" { sync 12 "Ability" id="JUMP" before=12 after=0; }
loop "cycle" start=2 every=5 {
event "pulse" 0 name="Pulse"
branch "order" open=1 close=2 {
option "left" { when "Ability" id="LEFT"; }
option "right" { when "Ability" id="RIGHT"; }
}
}`,
      corrected = advance(start(body), 1000, "JUMP");
    expect(corrected.loops[0]?.iteration).toBe(2);
    expect(corrected.cues.map((cue) => cue.eventId)).toEqual(["anchor", "pulse"]);
    expect(corrected.diagnostics.filter((item) => item.kind === "skipped")).toHaveLength(2);
    expect(corrected.history.map((item) => item.optionId)).toEqual([undefined, undefined]);
  });

  it("fails closed on simultaneous loop bodies and ambiguous exit watchers", () => {
    const body = `loop "one" start=2 every=5 { until "Ability" id="EXIT" at=1; }
loop "two" start=4 every=5 { until "Ability" id="EXIT" at=1; }`,
      ambiguous = advance(start(body), 1000, "EXIT"),
      conflict = advance(ambiguous, 4000);
    expect(ambiguous.diagnostics).toEqual([{ id: "loop-exit", kind: "ambiguous" }]);
    expect(conflict.loops.map((item) => item.status)).toEqual(["running", "blocked"]);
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
    expect(frame.loops[0]?.status).toBe("running");
    expect(frame.branches[0]?.status).toBe("open");
    expect(frame.diagnostics).toEqual([{ id: "loop-exit", kind: "ambiguous" }]);
  });

  it.each([
    [1049, 2000],
    [1051, 2100],
  ])("starts an option's zero-offset loop at original precision %s", (selectedAtMs, nextAtMs) => {
    const body = `branch "order" open=0 close=3 {
option "left" { when "Ability" id="LEFT"; loop "zero" start=0 every=1 { event "pulse" 0 name="Pulse"; }; }
option "right" { when "Ability" id="RIGHT"; }
}`,
      selected = advance(start(body), selectedAtMs, "LEFT"),
      next = advance(selected, nextAtMs);
    expect(selected.cues.filter((cue) => cue.eventId === "pulse").map((cue) => cue.atMs)).toEqual([
      selectedAtMs,
    ]);
    expect(next.cues.filter((cue) => cue.eventId === "pulse").map((cue) => cue.atMs)).toEqual([
      nextAtMs,
    ]);
    expect(selected.diagnostics).toEqual([]);
  });

  it("applies a same-timestamp parent sync before starting an option-owned zero loop", () => {
    const body = `event "anchor" 0 name="Anchor" { sync 0 "Ability" id="SYNC" before=0 after=3; }
branch "order" open=0 close=3 {
option "left" { when "Ability" id="LEFT"; event "zero" 0 name="Zero"
loop "loop" start=0 every=1 { event "pulse" 0 name="Pulse"; }
}
option "right" { when "Ability" id="RIGHT"; }
}`,
      selected = advance(start(body), 1051, "LEFT", "SYNC"),
      next = advance(selected, 2151);
    expect(selected.cues).toEqual([]);
    expect(next.cues.map((cue) => cue.eventId)).toEqual(["zero", "pulse"]);
    expect(next.cues.map((cue) => cue.atMs)).toEqual([2151, 2151]);
  });
});
