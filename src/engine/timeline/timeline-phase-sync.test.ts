import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";
import { timelineRuntime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const read = (entry: string, sync = 'sync 5 "Ability" id="ANCHOR"') =>
    timelineDocument.read(`timeline 2 "Phase sync" {
      start "Ability" id="START"
      wipe "Ability" id="WIPE"
	phase first {      step main { enter "Ability" id="START";		}
	}
	phase second {      step main { enter "Ability" id="SECOND" from="first/main" {			};		}
	}
	phase next {      step main {
        ${entry}
        ${sync}
        event hit 10 name="Hit"
		}
	}
}`),
  advance = (frame: ReturnType<typeof timelineRuntime.create>, atMs: number, ...ids: string[]) =>
    timelineRuntime.step(frame, {
      kind: "advance",
      atMs,
      signals: ids.map((id) => ({ kind: "Ability", fields: { id } })),
    }),
  entry = 'enter "Ability" id="NEXT" { from "first/main" "second/main"; }';

describe("phase entry lists and direct synchronization", () => {
  it.each([
    "from",
    'from "first/main" "first/main"',
    'from "missing/main"',
    'from "first/main" { field "id" "X"; }',
    'from "first/main"; from "second/main"',
  ])("rejects invalid entry lists: %s", (list) => {
    expect(() => read(`enter "Ability" id="NEXT" { ${list}; }`)).toThrow(
      /Too small|Duplicate phase|Unknown phase|Only enter supports a from list|Specify one from property or list/,
    );
  });

  it("rejects a from property combined with a from list", () => {
    expect(() =>
      read('enter "Ability" id="NEXT" from="first/main" { from "first/main"; }'),
    ).toThrow("Specify one from property or list");
  });

  it("applies a guarded checkpoint offset only from the listed step", () => {
    const initial = timelineRuntime.create(
      read('enter "Ability" id="NEXT" resume-at=7 { from "first/main"; }'),
    );
    expect(advance(initial, 0, "NEXT").running).toBe(false);
    const starting = advance(initial, 1000, "START");
    const other = advance(starting, 1500, "SECOND");
    expect(advance(other, 2000, "NEXT").phaseId).toBe("second/main");
    const resumed = advance(starting, 2000, "NEXT");
    expect(resumed.phaseId).toBe("next/main");
    expect(
      timelineRuntime.upcoming(resumed, 10).find(({ eventId }) => eventId === "next/main/hit")
        ?.remainingMs,
    ).toBe(3000);
  });

  it.each([false, true])("enters from either listed phase (second=%s)", (second) => {
    let frame = advance(timelineRuntime.create(read(entry)), 0, "START");
    if (second) {
      frame = advance(frame, 1000, "SECOND");
    }
    const next = advance(frame, 2000, "NEXT");
    expect(next.phaseId).toBe("next/main");
    expect(next.diagnostics).toEqual([]);
    expect(advance(next, 3000, "NEXT").clocks).toEqual(next.clocks);
  });

  it("collects direct sync subscriptions without event definitions or cue targets", () => {
    const document = read(entry);
    expect(timelinePlan.definitions(document).map((event) => event.id)).toEqual(["next/main/hit"]);
    expect(
      timelinePlan.signals(document).some((signal) => signal.fields.id?.values[0] === "ANCHOR"),
    ).toBe(true);
    expect(() =>
      timelinePlan.read(document, [
        { id: "invalid", beforeMs: 0, on: { kind: "timelineCue", eventId: "ANCHOR" } },
      ]),
    ).toThrow("Unknown timeline event");
  });

  it("keeps listening within the window, corrects the phase, and clears on wipe", () => {
    const document = read(entry);
    const entered = advance(advance(timelineRuntime.create(document), 0, "START"), 1000, "NEXT");
    const corrected = advance(entered, 6500, "ANCHOR");
    const repeated = advance(corrected, 6700, "ANCHOR");
    expect(timelineRuntime.upcoming(corrected, 10)[0]?.remainingMs).toBe(5000);
    expect(timelineRuntime.upcoming(repeated, 10)[0]?.remainingMs).toBe(5000);
    expect(repeated.cues).toEqual([]);
    expect(advance(repeated, 11700).cues.map((cue) => cue.eventId)).toEqual(["next/main/hit"]);
    const wiped = advance(repeated, 7000, "WIPE");
    expect(wiped.scopes).toEqual([]);
    expect(advance(wiped, 7100, "ANCHOR").running).toBe(false);
  });

  it.each([false, true])(
    "uses declaration order for mixed sync ties (phase first=%s)",
    (phaseFirst) => {
      const direct = 'sync 5 "Ability" id="ANCHOR" before=3 after=2';
      const document = timelineDocument.read(`timeline 2 "Tie" {
      start "Ability" id="START"
	phase first {      step main {
        enter "Ability" id="START"
        ${phaseFirst ? direct : ""}
        event event-first 10 name="Hit" {
          sync 4 "Ability" id="ANCHOR" before=2 after=3
			}
        ${phaseFirst ? "" : direct}
		}
	}
}`);
      const frame = advance(advance(timelineRuntime.create(document), 0, "START"), 5000, "ANCHOR");
      expect(timelineRuntime.upcoming(frame, 10)[0]?.remainingMs).toBe(phaseFirst ? 5000 : 6000);
      expect(frame.diagnostics).toEqual([]);
    },
  );

  it("ignores a direct sync outside its window", () => {
    const entered = advance(advance(timelineRuntime.create(read(entry)), 0, "START"), 1000, "NEXT");
    const frame = advance(entered, 9000, "ANCHOR");
    expect(timelineRuntime.upcoming(frame, 10)[0]?.remainingMs).toBe(2000);
  });

  it.each([
    [2499, 7501],
    [2500, 5000],
    [7499, 5000],
    [7500, 2500],
  ])("uses a closed lower and open upper sync window at %s", (atMs, remainingMs) => {
    const entered = advance(advance(timelineRuntime.create(read(entry)), 0, "START"), 0, "NEXT");
    const frame = advance(entered, atMs, "ANCHOR");
    expect(timelineRuntime.upcoming(frame, 10)[0]?.remainingMs).toBe(remainingMs);
  });

  it("removes phase anchors on a transition", () => {
    const document = timelineDocument.read(
      `timeline 2 "Closure" {
    start "Ability" id="START"
    phase first {
        step main {
            enter "Ability" id="START"
            sync 5 "Ability" id="ANCHOR"
        }
    }
    phase next {
        step main {
            enter "Ability" id="NEXT" from="first/main"
            event hit 10 name="Hit"
        }
    }
}
`,
    );
    const entered = advance(advance(timelineRuntime.create(document), 0, "START"), 1000, "NEXT");
    const observed = advance(entered, 5500, "ANCHOR");
    expect(observed.clocks).toEqual(entered.clocks);
    expect(observed.diagnostics).toEqual([]);
    expect(timelineRuntime.upcoming(observed, 10)[0]?.remainingMs).toBe(5500);
  });
});
