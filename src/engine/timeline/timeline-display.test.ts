import { expect, it, vi } from "vite-plus/test";

import { timelineDisplay } from "./timeline-display";
import { timelineDocument } from "./timeline-document";
import { timelineRuntime as runtime } from "./timeline-runtime";
import { projectStatus } from "./timeline-status";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(
    `timeline 2 "Display" {
    start "Ability" id="START"
    phase internal_phase {
        step main {
            enter "Ability" id="START"
            event common 20 name="Shared"
            branch internal_branch open=1 close=3 {
                option internal_left {
                    when "Ability" id="LEFT"
                    event left 1 name="Spread" icon="mechanic.spread"
                }
                option internal_right {
                    when "Ability" id="RIGHT"
                    event right 2 name="Stack" icon="mechanic.stack"
                    event hidden 3 name="Hidden" visible=#false
                }
                merge {
                    when "Ability" id="MERGE" at=5 before=1 after=2
                    event merged 1 name="Merged"
                }
            }
        }
    }
    phase internal_loop {
        step main {
            enter "Ability" id="LOOP"
            loop cycle start=0 every=5 count=3 {
                event pulse 1 name="Pulse" icon="mechanic.raidwide"
            }
        }
    }
}
`,
  ),
  advance = (frame: ReturnType<typeof runtime.create>, atMs: number, ...ids: string[]) =>
    runtime.step(frame, {
      kind: "advance",
      atMs,
      signals: ids.map((id) => ({ kind: "Ability", fields: { id } })),
    }),
  start = () => advance(runtime.create(document), 0, "START");

it("keeps scheduled repeats distinct from previous runs of the same step", () => {
  const repeated = timelineDocument.read(`timeline 2 "Repeats" {
    start Ability id=START
    phase fight {
      step cycle {
        enter Ability id=START
        after 10 from="fight/cycle"
        loop cycle start=0 every=3 count=2 { event hit 1 name=Hit; }
      }
    }
  }`);
  const first = advance(runtime.create(repeated), 0, "START");
  const last = advance(first, 3500);
  const markers = timelineDisplay(last).filter((row) => row.kind === "loop");
  expect(markers[0]).toMatchObject({ iteration: 2, totalIterations: 2, loopPreview: false });
  expect(markers[1]).toMatchObject({ iteration: 1, totalIterations: 2, loopPreview: true });
  expect(markers[1]?.id).not.toBe(markers[2]?.id);
  const next = timelineDisplay(advance(last, 7000));
  expect(next[0]).toEqual(markers[1]);
  expect(next[1]).toMatchObject({ kind: "event", remainingMs: 4000 });
});

it("preserves only finished, delivered mechanics at the phase deadline", () => {
  const phases = timelineDocument.read(`timeline 2 "Phases" {
    start Ability id=START
    phase fight {
      step first {
        enter Ability id=START
        event hit 1 duration=1 name=Hit
        event interrupted 1 duration=2 name=Interrupted
        event cancelled 2 name=Cancelled
      }
      step second { after 2 from="fight/first"; event next 5 name=Next; }
    }
  }`);
  const first = advance(runtime.create(phases), 0, "START");
  const closed = advance(first, 2001);
  expect(projectStatus(closed, true)?.completed).toMatchObject([{ name: "Hit", age: 1 }]);
  expect(projectStatus(advance(closed, 3999), true)?.completed).toMatchObject([{ age: 1999 }]);
  expect(projectStatus(advance(closed, 4000), true)?.completed).toEqual([]);
  const reset = runtime.step(closed, { kind: "reset", atMs: 2050 });
  expect(projectStatus(advance(reset, 2100, "START"), true)?.completed).toEqual([]);
});

it("reuses document definitions without sharing labels between documents or freezing frame times", () => {
  const frame = start();
  expect(timelineDisplay(frame)).toContainEqual(
    expect.objectContaining({
      eventId: "internal_phase/main/common",
      name: "Shared",
      remainingMs: 20000,
    }),
  );
  const other = timelineDocument.read(
    `timeline 2 "Other" {
    start "Ability" id="START"
    phase other {
        step main {
            enter "Ability" id="START"
            event common 5 name="Different"
        }
    }
}
`,
  );
  const second = advance(runtime.create(other), 0, "START");
  expect(timelineDisplay(second)).toContainEqual(
    expect.objectContaining({ eventId: "other/main/common", name: "Different", remainingMs: 5000 }),
  );
  expect(timelineDisplay(advance(frame, 1000))).toContainEqual(
    expect.objectContaining({
      eventId: "internal_phase/main/common",
      name: "Shared",
      remainingMs: 19000,
    }),
  );
});

it("projects alternatives and merge offsets without executing or mutating them", () => {
  const frame = start(),
    before = JSON.stringify(frame),
    rows = timelineDisplay(frame);
  const choice = rows.find((row) => row.kind === "choice");
  expect(choice?.options.map(({ actions }) => actions)).toMatchObject([
    [
      {
        eventId: "internal_phase/main/internal_branch/internal_left/left",
        relative: true,
        remainingMs: 1000,
        icon: "mechanic.spread",
      },
    ],
    [
      {
        eventId: "internal_phase/main/internal_branch/internal_right/right",
        relative: true,
        remainingMs: 2000,
      },
    ],
  ]);
  expect(rows.filter((row) => row.kind === "event")).toMatchObject([
    {
      eventId: "internal_phase/main/internal_branch/merge/merged",
      relative: true,
      remainingMs: 1000,
    },
    { eventId: "internal_phase/main/common", relative: false, remainingMs: 20000 },
  ]);
  expect(rows.filter((row) => row.kind !== "event").map(({ kind }) => kind)).toEqual([
    "choice",
    "merge",
  ]);
  expect(runtime.upcoming(frame, 20).map(({ eventId }) => eventId)).toEqual([
    "internal_phase/main/common",
  ]);
  expect(JSON.stringify(frame)).toBe(before);
});

it("hides discarded alternatives and replaces merge offsets with observed countdowns", () => {
  const selected = advance(start(), 1000, "LEFT"),
    rows = timelineDisplay(selected),
    merged = advance(selected, 5000, "MERGE");
  expect(rows.some((row) => row.kind === "choice")).toBe(false);
  expect(rows.filter((row) => row.kind === "event").map((row) => row.eventId)).toEqual([
    "internal_phase/main/internal_branch/internal_left/left",
    "internal_phase/main/internal_branch/merge/merged",
    "internal_phase/main/common",
  ]);
  expect(timelineDisplay(merged)).toMatchObject([
    { kind: "merge", relative: false },
    {
      kind: "event",
      eventId: "internal_phase/main/internal_branch/merge/merged",
      relative: false,
      remainingMs: 1000,
    },
    { kind: "event", eventId: "internal_phase/main/common" },
  ]);
});

it("shows only the current iteration number and retains runtime occurrence identities", () => {
  const first = advance(start(), 1000, "LOOP"),
    second = advance(first, 6500),
    rows = timelineDisplay(second);
  expect(rows.filter((row) => row.kind === "loop")).toMatchObject([{ iteration: 2 }]);
  expect(rows.filter((row) => row.kind === "event").map((row) => row.id)).toEqual(
    runtime.upcoming(second, 20).map(({ occurrenceId }) => occurrenceId),
  );
  expect(timelineDisplay(runtime.create(document))).toEqual([]);
});

it("does not offer choices after their selection window has closed", () => {
  const closed = advance(start(), 3000),
    rows = timelineDisplay(closed);
  expect(closed.branches[0]?.status).toBe("unresolved");
  expect(rows.some((row) => row.kind === "choice")).toBe(false);
  expect(rows.filter((row) => row.kind === "event").map((row) => row.eventId)).toEqual([
    "internal_phase/main/internal_branch/merge/merged",
    "internal_phase/main/common",
  ]);
});

it("hides an expired merge preview without changing branch execution history", () => {
  const closed = advance(start(), 7000),
    before = JSON.stringify(closed);
  expect(
    timelineDisplay(closed)
      .filter((row) => row.kind === "event")
      .map((row) => row.eventId),
  ).toEqual(["internal_phase/main/common"]);
  expect(JSON.stringify(closed)).toBe(before);
  expect(closed.branches[0]?.status).toBe("unresolved");
});

it("keeps the loop iteration visible when the loop body contains only a branch", () => {
  const loopDocument = timelineDocument.read(
      `timeline 2 "Branch loop" {
    start "Ability" id="START"
    phase phase {
        step main {
            enter "Ability" id="START"
            loop cycle start=0 every=5 count=3 {
                branch route open=0 close=2 {
                    option left {
                        when "Ability" id="LEFT"
                        event left 1 name="Left"
                    }
                    option right {
                        when "Ability" id="RIGHT"
                        event right 1 name="Right"
                    }
                }
            }
        }
    }
}
`,
    ),
    first = advance(runtime.create(loopDocument), 0, "START"),
    second = advance(first, 5000);
  expect(timelineDisplay(first).filter((row) => row.kind === "loop")).toMatchObject([
    { iteration: 1 },
  ]);
  expect(timelineDisplay(second).filter((row) => row.kind === "loop")).toMatchObject([
    { iteration: 2 },
  ]);
});
