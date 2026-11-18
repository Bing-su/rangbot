import { expect, it, vi } from "vite-plus/test";

import { timelineDisplay } from "./timeline-display";
import { timelineDocument } from "./timeline-document";
import { timelineRuntime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });
const document = `timeline 2 "Scheduled phase fallback" {
    start "Ability" id="START"
    wipe "Ability" id="WIPE"
    phase one {
        step main {
            enter "Ability" id="START"
            event one-before 1 name="Before"
            event one-deadline 2 name="Cancelled at transition"
            event one-sync 3 name="Clock" visible=#false {
                sync 3 "Ability" id="SYNC" before=10 after=10
            }
        }
    }
    phase two {
        step main {
            enter "Ability" id="NEXT" from="one/main"
            after 2 from="one/main"
            event two-zero 0 name="Transition"
            event two-next 1 name="Next"
            event two-deadline 2 name="Last attack"
            event two-after 2.1 name="After transition"
        }
    }
    phase three {
        step main {
            after 2 from="two/main"
            event three-zero 0 name="Third"
        }
    }
}
`;
const advance = (
  frame: ReturnType<typeof timelineRuntime.create>,
  atMs: number,
  ...ids: string[]
) =>
  timelineRuntime.step(frame, {
    kind: "advance",
    atMs,
    signals: ids.map((id) => ({ kind: "Ability", fields: { id } })),
  });
const started = () => advance(timelineRuntime.create(timelineDocument.read(document)), 0, "START");

it("transitions at logical deadlines on sparse ticks and cancels equal-time old work", () => {
  const frame = advance(started(), 5000);
  expect(frame.phaseId).toBe("three/main");
  expect(frame.cues.map((cue) => [cue.eventId, cue.dueMs])).toEqual([
    ["one/main/one-before", 1000],
    ["two/main/two-zero", 2000],
    ["two/main/two-next", 3000],
    ["three/main/three-zero", 4000],
  ]);
  expect(frame.diagnostics).toEqual([]);
});

it.each([1500, 2000])(
  "lets a %ims observed transition win over its timer without entering twice",
  (atMs) => {
    const frame = advance(started(), atMs, "NEXT");
    expect(frame.phaseId).toBe("two/main");
    expect(frame.cues.filter((cue) => cue.eventId === "two/main/two-zero")).toHaveLength(1);
    expect(advance(frame, atMs + 2000).phaseId).toBe("three/main");
    expect(frame.diagnostics).toEqual([]);
  },
);

it("uses a corrected phase clock and skips crossed work when a sync passes the deadline", () => {
  const frame = advance(started(), 500, "SYNC");
  expect(frame.phaseId).toBe("two/main");
  expect(frame.cues.map((cue) => cue.eventId)).toContain("two/main/two-next");
  expect(frame.cues.map((cue) => cue.eventId)).not.toContain("two/main/two-zero");
  expect(
    frame.clocks.find(
      (clock) => clock.id === frame.scopes.find((scope) => scope.parentId !== undefined)?.clockId,
    )?.originMs,
  ).toBe(-500);
});

it("cancels scheduled transitions on wipe and rearms only on a new start", () => {
  const wiped = advance(started(), 2000, "WIPE");
  expect(advance(wiped, 5000).phaseId).toBeUndefined();
  const restarted = advance(wiped, 6000, "START");
  expect(advance(restarted, 8000).phaseId).toBe("two/main");
});

it("previews boundary rows in current and scheduled steps without executing them", () => {
  const frame = started();
  expect(timelineRuntime.upcoming(frame, 10).map((row) => [row.eventId, row.remainingMs])).toEqual([
    ["one/main/one-before", 1000],
    ["one/main/one-deadline", 2000],
    ["two/main/two-zero", 2000],
    ["two/main/two-next", 3000],
    ["two/main/two-deadline", 4000],
    ["three/main/three-zero", 4000],
  ]);
  expect(timelineDisplay(frame).filter((row) => row.kind === "event")).toHaveLength(6);
  expect(frame.phaseId).toBe("one/main");
  expect(frame.cues).toEqual([]);
});

const timedStart = () =>
  advance(
    timelineRuntime.create(
      timelineDocument.read(
        document.replace(
          'id="NEXT" from="one/main"',
          'id="NEXT" from="one/main" at=2 before=1 after=1',
        ),
      ),
    ),
    0,
    "START",
  );

it("accepts one late transition observation within the inherited window without replaying cues", () => {
  const timed = advance(timedStart(), 2000),
    corrected = advance(timed, 2500, "NEXT");
  expect(corrected.phaseId).toBe("two/main");
  expect(corrected.cues).toEqual([]);
  expect(
    timelineRuntime.upcoming(corrected, 10).find((row) => row.eventId === "two/main/two-next")
      ?.remainingMs,
  ).toBe(1000);
  const duplicate = advance(corrected, 2700, "NEXT");
  expect(
    timelineRuntime.upcoming(duplicate, 10).find((row) => row.eventId === "two/main/two-next")
      ?.remainingMs,
  ).toBe(800);
});

it.each([3000, 3100])(
  "ignores late observations at or beyond the inherited window end %i",
  (atMs) => {
    const frame = advance(timedStart(), atMs, "NEXT");
    expect(frame.cues.map((cue) => cue.eventId)).toContain("two/main/two-next");
    expect(advance(frame, 4000).phaseId).toBe("three/main");
  },
);

it.each([
  [2200, 3500],
  [2300, 3100],
])(
  "preserves the late entry window only if a sync at %i leaves the origin unchanged",
  (alignAt, dueMs) => {
    const model = timelineDocument.read(
      document
        .replace('id="NEXT" from="one/main"', 'id="NEXT" from="one/main" at=2 before=1 after=1')
        .replace(
          "event two-next",
          "sync 0.2 Ability id=ALIGN before=0 after=0.2\n            event two-next",
        ),
    );
    const initial = advance(timelineRuntime.create(model), 0, "START");
    const aligned = advance(initial, alignAt, "ALIGN");
    const observed = advance(aligned, 2500, "NEXT");
    const duplicate = advance(observed, 2700, "NEXT");
    const output = advance(duplicate, 3600);
    expect(output.cues.find((cue) => cue.eventId === "two/main/two-next")?.dueMs).toBe(dueMs);
  },
);

it("preserves late correction when a same-signal ordinary sync wins without moving the clock", () => {
  const model = timelineDocument.read(
    document
      .replace('id="NEXT" from="one/main"', 'id="NEXT" from="one/main" at=2 before=1 after=1')
      .replace(
        "event two-next",
        "sync 0.3 Ability id=NEXT before=0 after=0.1\n            event two-next",
      ),
  );
  const initial = advance(timelineRuntime.create(model), 0, "START");
  const aligned = advance(initial, 2300, "NEXT");
  const corrected = advance(aligned, 2500, "NEXT");
  const output = advance(corrected, 3600);
  expect(output.cues.find((cue) => cue.eventId === "two/main/two-next")?.dueMs).toBe(3500);
});

it("does not inherit a correction window after an observed early transition", () => {
  const frame = advance(advance(timedStart(), 1500, "NEXT"), 2000, "NEXT");
  expect(
    timelineRuntime.upcoming(frame, 10).find((row) => row.eventId === "two/main/two-next")
      ?.remainingMs,
  ).toBe(500);
});

it.each([
  [
    `phase next {
    step main {
        after 0 from="one/main"
    }
}
`,
    "Phase delay must be positive",
  ],
  [
    `phase next {
    step main {
        after 1 from="missing/main"
    }
}
`,
    "Unknown phase: missing",
  ],
  [
    `phase next {
    step main {
        after 0 from="next/main"
    }
}
`,
    "Phase delay must be positive",
  ],
  [
    `phase next {
    step main {
        after 1 from="one/main"
        after 2 from="one/main"
    }
}
`,
    "Duplicate timed transition from phase: one",
  ],
])("rejects invalid scheduled transitions %s", (extra, reason) => {
  expect(() =>
    timelineDocument.read(
      `timeline 2 "Invalid" {
	phase one { step main { enter "Ability" id="START";		};	}
 ${extra} }`,
    ),
  ).toThrow(reason);
});
