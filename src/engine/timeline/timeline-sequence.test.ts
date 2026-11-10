import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";
import { timelineRuntime as runtime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const read = (body: string) =>
    timelineDocument.read(`timeline 2 "Sequence test" {
      start "Ability" id="START"
      wipe "Ability" id="WIPE"
	phase first {      step main {
        enter "Ability" id="START"
        ${body}
		}
	}
	phase second {      step main {
        enter "Ability" id="NEXT" from="first/main" {			}
        reaction reaction {
          on "Ability" id="NEXT"
          event second 0 name="Second"
			}
		}
	}
}`),
  advance = (frame: ReturnType<typeof runtime.create>, atMs: number, ...ids: string[]) =>
    runtime.step(frame, {
      atMs,
      kind: "advance",
      signals: ids.map((id) => ({ fields: { id }, kind: "Ability" })),
    }),
  body = `event "parent" 5 name="Parent" {
    sync 5 "Ability" id="PARENT" before=5 after=5
    sync 5 "Ability" id="BOTH" before=5 after=5
}
reaction "reaction" {
    on "Ability" id="GO"
    on "Ability" id="GO"
    on "Ability" id="TOGETHER"
    event "open" 0 name="Open" {
        sync 1 "Ability" id="GO"
    }
    event "hit" 3 name="Hit" {
        sync 2 "Ability" id="LOCAL"
        sync 2 "Ability" id="BOTH"
    }
}
reaction "sibling" {
    on "Ability" id="SIDE"
    on "Ability" id="TOGETHER"
    event "side" 5 name="Side"
}
`,
  start = () => advance(runtime.create(read(body)), 0, "START"),
  rows = (frame: ReturnType<typeof start>) =>
    Object.fromEntries(runtime.upcoming(frame, 10).map((row) => [row.eventId, row.remainingMs]));

describe("phase-local timeline sequences", () => {
  it.each([
    'reaction "x" { on "Ability"; }',
    'reaction "x" { event "only" 1 name="Only"; }',
    'reaction "x" { on "Ability" at=1; event "only" 1 name="Only"; }',
    'reaction "reaction" { on "Ability"; event "duplicate" 1 name="Duplicate"; }',
  ])("rejects invalid sequence: %s", (invalid) => {
    expect(() => read(`${body}\n${invalid}`)).toThrow(
      /(Duplicate (event|sequence) ID|sequence (requires|on does not support))/,
    );
  });

  it("includes sequence events, subscriptions and bindings in the authoring plan", () => {
    const document = read(body);
    expect(timelinePlan.signals(document).map((signal) => signal.fields.id?.values[0])).toContain(
      "SIDE",
    );
    expect(
      timelinePlan.read(document, [
        {
          beforeMs: 500,
          id: "warn",
          on: { eventId: "first/main/reaction/reaction/hit", kind: "timelineCue" },
        },
      ]),
    ).toHaveLength(1);
    expect(timelinePlan.definitions(document).map(({ id }) => id)).toContain(
      "first/main/reaction/reaction/hit",
    );
  });

  it("restarts only the matched schedule and never reuses its starting signal for sync", () => {
    const first = advance(start(), 1000, "GO", "SIDE"),
      restarted = advance(first, 2000, "GO");
    expect(first.cues.map((cue) => cue.eventId)).toEqual(["first/main/reaction/reaction/open"]);
    expect(rows(first)).toEqual({
      "first/main/reaction/reaction/hit": 3000,
      "first/main/reaction/reaction/open": 0,
      "first/main/parent": 4000,
      "first/main/reaction/sibling/side": 5000,
    });
    expect(restarted.cues[0]?.occurrenceId).not.toBe(first.cues[0]?.occurrenceId);
    expect(restarted.cancelledScopes.map((owner) => owner.id)).toEqual([first.cues[0]?.scopeId]);
    expect(rows(restarted)).toEqual({
      "first/main/reaction/reaction/hit": 3000,
      "first/main/reaction/reaction/open": 0,
      "first/main/parent": 3000,
      "first/main/reaction/sibling/side": 4000,
    });
  });

  it("isolates clock corrections and arbitrates competing syncs before delivery", () => {
    const first = advance(start(), 1000, "GO", "SIDE"),
      ambiguous = advance(first, 2000, "BOTH"),
      local = advance(ambiguous, 2100, "LOCAL"),
      parent = advance(local, 2200, "PARENT");
    expect(ambiguous.diagnostics).toContainEqual({ id: "sync", kind: "ambiguous" });
    expect(rows(ambiguous)).toEqual({
      "first/main/reaction/reaction/hit": 2000,
      "first/main/parent": 3000,
      "first/main/reaction/sibling/side": 4000,
    });
    expect(rows(local)).toEqual({
      "first/main/reaction/reaction/hit": 1000,
      "first/main/parent": 2900,
      "first/main/reaction/sibling/side": 3900,
    });
    expect(rows(parent)).toEqual({
      "first/main/reaction/reaction/hit": 900,
      "first/main/parent": 0,
      "first/main/reaction/sibling/side": 3800,
    });
  });

  it("starts independent schedules from one observation and stops syncing completed ones", () => {
    const first = advance(start(), 1000, "TOGETHER"),
      completed = advance(first, 4000),
      parent = advance(completed, 4100, "BOTH");
    expect(rows(first)).toEqual({
      "first/main/reaction/reaction/hit": 3000,
      "first/main/reaction/reaction/open": 0,
      "first/main/parent": 4000,
      "first/main/reaction/sibling/side": 5000,
    });
    expect(completed.cues.map((cue) => cue.eventId)).toEqual(["first/main/reaction/reaction/hit"]);
    expect(parent.diagnostics).toEqual([]);
    expect(parent.cues.map((cue) => cue.eventId)).toEqual(["first/main/parent"]);
    expect(rows(parent)).toEqual({
      "first/main/parent": 0,
      "first/main/reaction/sibling/side": 1900,
    });
  });

  it("cancels equal-time forecasts on phase exit and consumes entry signals", () => {
    const first = advance(start(), 1000, "GO"),
      next = advance(first, 4000, "NEXT"),
      activated = advance(next, 4000, "NEXT");
    expect(next.phaseId).toBe("second/main");
    expect(next.cues).toEqual([]);
    expect(activated.cues.map((cue) => cue.eventId)).toEqual([
      "second/main/reaction/reaction/second",
    ]);
    expect(advance(first, 4000, "WIPE").cues).toEqual([]);
  });
});
