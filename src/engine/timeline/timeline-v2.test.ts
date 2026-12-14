import directSyncs from "$project/tests/fixtures/timeline-contract/direct-syncs.kdl?raw";
import { expect, it, vi } from "vite-plus/test";

import { timelineDisplay } from "./timeline-display";
import { timelineDocument } from "./timeline-document";
import { timelineInspection } from "./timeline-inspection";
import { timelineRuntime } from "./timeline-runtime";
import { projectStatus } from "./timeline-status";

vi.setConfig({ testTimeout: 5000 });

const source = `timeline 2 "Choice" {
    start Pull
    wipe Wipe
    phase fight {
        step opening {
            enter Pull
            choice dodge at=5 {
                shared {
                    event common 3 name=Common
                }
                option left {
                    when Left
                    event attack 4 name=Left
                }
                option right {
                    when Right
                    event attack 4 name=Right
                }
                join "fight/end" after=6 {
                    when Join
                }
            }
        }
        step end {
            event hit 1 name=End
        }
    }
}
`;
const advance = (
  frame: ReturnType<typeof timelineRuntime.create>,
  atMs: number,
  ...kinds: string[]
) =>
  timelineRuntime.step(frame, {
    kind: "advance",
    atMs,
    signals: kinds.map((kind) => ({ kind, fields: {} })),
  });

it("keeps boundary candidates ahead of a simultaneous join", () => {
  const document = timelineDocument.read(
    source.replaceAll("attack 4", "attack 6").replace("hit 1", "hit 0"),
  );
  const frame = advance(timelineRuntime.create(document), 0, "Pull");
  expect(timelineDisplay(frame).map((row) => (row.kind === "event" ? row.name : row.kind))).toEqual(
    ["Common", "choice", "merge", "End"],
  );
});

it("shares option and merge anchor corrections with the parent clock", () => {
  let frame = advance(timelineRuntime.create(timelineDocument.read(directSyncs)), 0, "Pull");
  frame = advance(advance(frame, 500, "Left"), 1800, "Adjust");
  frame = advance(frame, 2800);
  expect(frame.cues.map((cue) => cue.eventId)).toEqual(["fight/main/pick/left/hit"]);
  frame = advance(advance(frame, 4000, "Merge"), 5200, "MergeAdjust");
  expect(advance(frame, 6200).cues.map((cue) => cue.eventId)).toEqual([
    "fight/main/pick/merge/hit",
  ]);
});

it("synchronizes the fight with a direct root anchor", () => {
  const document = timelineDocument.read(`timeline 2 "Root" {
    start Pull
    sync 2 Anchor before=1 after=1
    event hit 4 name=Hit
  }`);
  const frame = advance(advance(timelineRuntime.create(document), 0, "Pull"), 1500, "Anchor");
  expect(frame.clocks[0]?.originMs).toBe(-500);
  expect(timelineRuntime.project(frame, { horizonMs: 3000, maxRows: 1 }).rows[0]).toMatchObject({
    eventId: "hit",
    remainingMs: 2000,
    originBasis: "observed",
  });
});

it("keeps shared identity on nominal and selected routes and rejects early shared cues", () => {
  const document = timelineDocument.read(source);
  const frame = advance(timelineRuntime.create(document), 0, "Pull");
  const shared = "fight/opening/dodge/shared/common";
  expect(advance(frame, 8000).cues.map((cue) => cue.eventId)).toContain(shared);
  expect(advance(advance(frame, 5100, "Left"), 8100).cues.map((cue) => cue.eventId)).toContain(
    shared,
  );
  expect(() =>
    timelineRuntime.create(document, [
      {
        id: "preview",
        beforeMs: 0,
        on: { kind: "timelineCue", eventId: "fight/opening/dodge/preview/attack" },
      },
    ]),
  ).toThrow("Unknown timeline event");
  expect(() =>
    timelineRuntime.create(document, [
      { id: "early", beforeMs: 1000, on: { kind: "timelineCue", eventId: shared } },
    ]),
  ).toThrow("Shared cue precedes");
});

it("preserves the authored event line through choice expansion", () => {
  const document = timelineDocument.read(source);
  const shared = document.phases.flatMap((phase) => phase.events).filter((event) => event.shared);
  expect(shared).toHaveLength(3);
  expect(new Set(shared.map((event) => event.id)).size).toBe(1);
  for (const event of shared) {
    expect(source.split("\n")[event.sourceLine - 1]).toContain("event common");
  }
  const rows = timelineInspection
    .inspect(source)
    .rows.filter((row) => row.id.endsWith("/shared/common"));
  expect(rows).toHaveLength(3);
  expect(new Set(rows.map((row) => row.key)).size).toBe(3);
  expect(new Set(rows.map((row) => row.owner)).size).toBe(3);
});

it("suspends only the timeline until reset after ambiguous control", () => {
  const document = timelineDocument.read(`timeline 2 "Ambiguous" {
    start Pull
    wipe Wipe
    phase fight {
        step one {
            enter Pull
            event first 1 name=First
        }
        step two {
            enter Collision from="fight/one"
        }
        step three {
            enter Collision from="fight/one"
        }
    }
}
`);
  const started = advance(timelineRuntime.create(document), 0, "Pull");
  const stopped = advance(started, 500, "Collision");
  expect(stopped.timelineError?.kind).toBe("ambiguous");
  expect(stopped.scopes).toHaveLength(1);
  expect(stopped.occurrences).toEqual([]);
  expect(advance(stopped, 1000, "Pull").cues).toEqual([]);
  expect(advance(advance(stopped, 1000, "Wipe"), 1500, "Pull").timelineError).toBeUndefined();
});

it("rejects v1 and phase bodies that still own clocks", () => {
  expect(() => timelineDocument.read('timeline 1 "Old" {}')).toThrow("version 2");
  expect(() => timelineDocument.read('timeline 2 "Old" { phase fight { enter Pull; }; }')).toThrow(
    "phase contains only steps",
  );
});

it("projects every finite loop iteration without advancing execution", () => {
  const document = timelineDocument.read(`timeline 2 "Projection" {
    start Pull
    phase fight {
      step main {
        enter Pull
        loop hits start=0 every=2 count=3 { event hit 0.5 name=Hit; }
      }
    }
  }`);
  const frame = advance(timelineRuntime.create(document), 0, "Pull");
  const snapshot = JSON.stringify(frame);
  const projection = timelineRuntime.project(frame, { horizonMs: 5000, maxRows: 10 });
  expect(projection.rows.map((row) => row.remainingMs)).toEqual([500, 2500, 4500]);
  expect(projection.truncated).toBe(false);
  expect(timelineRuntime.project(frame, { horizonMs: 5000, maxRows: 2 }).reason).toBe("maxRows");
  expect(timelineRuntime.project(frame, { horizonMs: 5000, maxRows: 0 }).rows).toEqual([]);
  expect(JSON.stringify(frame)).toBe(snapshot);
  expect(advance(frame, 5000).cues.map((cue) => cue.eventId)).toEqual(
    Array.from({ length: 3 }, () => "fight/main/loop/hits/hit"),
  );
});

it("uses direct loop syncs to correct this and future iteration origins", () => {
  const loopSource = `timeline 2 "Loop" {
    start Pull
    phase fight {
      step main {
        enter Pull
        loop hits start=0 every=2 count=3 {
          sync 0.5 Anchor
          event hit 1.5 name=Hit
        }
      }
    }
  }`;
  const frame = advance(
    advance(timelineRuntime.create(timelineDocument.read(loopSource)), 0, "Pull"),
    1000,
    "Anchor",
  );
  expect(
    timelineRuntime
      .project(frame, { horizonMs: 5500, maxRows: 10 })
      .rows.map((row) => row.remainingMs),
  ).toEqual([1000, 3000, 5000]);
  expect(() => timelineDocument.read(loopSource.replace("sync 0.5", "sync 2"))).toThrow(
    "iteration boundary",
  );
});

it("traces timed transitions at their logical deadlines under sparse ticks", () => {
  const document = timelineDocument.read(`timeline 2 "Trace" {
    start Pull
    phase fight {
      step first { enter Pull; }
      step second { after 2 from="fight/first"; event hit 1 name=Hit; }
    }
  }`);
  const frame = advance(timelineRuntime.create(document, [], { trace: true }), 0, "Pull");
  const next = timelineRuntime.step(frame, {
    kind: "advance",
    atMs: 5000,
    sequence: 7,
    signals: [],
  });
  expect(next.trace).toContainEqual({
    kind: "transition",
    id: "fight/second",
    atMs: 2000,
    inputSequence: 7,
  });
  expect(frame.trace).toHaveLength(1);
});

it("reports the selected name and actual join without assuming every arrival is a join", () => {
  const authored = source
    .replace("option left {", 'option left name="West" {')
    .replace("step end {", "step end {\n enter Recover");
  const initial = timelineRuntime.create(timelineDocument.read(authored));
  const start = advance(initial, 0, "Pull");
  const chosen = advance(start, 5000, "Left");
  expect(projectStatus(chosen)?.signals).toMatchObject([
    { kind: "selected", name: "West", number: 1 },
  ]);
  expect(projectStatus(advance(chosen, 11000))?.signals).toEqual([
    { kind: "merged", id: "fight/opening/dodge" },
  ]);
  expect(projectStatus(advance(start, 11000))?.signals).toEqual([
    { kind: "merged", id: "fight/opening/dodge" },
  ]);
  expect(projectStatus(advance(chosen, 10000, "Join"))?.signals).toEqual([
    { kind: "merged", id: "fight/opening/dodge" },
  ]);
  const direct = advance(initial, 0, "Pull", "Recover");
  expect(direct.phaseId).toBe("fight/end");
  expect(projectStatus(direct)?.signals).toEqual([]);
});

it("uses the latest option window even when a bounded forecast omits candidates", () => {
  const authored = source.replace("when Left", "when Left before=1 after=1");
  const start = advance(timelineRuntime.create(timelineDocument.read(authored)), 0, "Pull");
  const open = advance(start, 6500);
  expect(timelineRuntime.project(open, { horizonMs: 10000, maxRows: 0 }).truncated).toBe(true);
  expect(projectStatus(open)?.signals).toEqual([]);
  expect(projectStatus(advance(open, 7500))?.signals).toEqual([
    { kind: "unresolved", id: "fight/opening/dodge" },
  ]);
});
