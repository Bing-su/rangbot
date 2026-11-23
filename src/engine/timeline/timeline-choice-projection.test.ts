import { expect, it, vi } from "vite-plus/test";

import { timelineDisplay } from "./timeline-display";
import { timelineDocument } from "./timeline-document";
import { timelineRuntime } from "./timeline-runtime";
vi.setConfig({ testTimeout: 5000 });

const source = `timeline 2 "Choices" {
  start Pull
  phase fight {
    step opening {
      enter Pull
      sync 8 Anchor
      choice dodge at=5 {
        shared { event common 3 name=Common; }
        option left { when Left; event hit 4 name=Left; event tail 5 name=Tail; }
        option right { when Right; event hit 4.5 name=Right; event tail 5.5 name=Tail; }
        option up { when Up; event hit 4 name=Up; event tail 5 name=Tail; }
        option down { when Down; event hit 4 name=Down; event tail 5 name=Tail; }
        join "fight/end" after=6
      }
    }
    step end { event joined 1 name=Joined; }
  }
}`;
const advance = (frame: ReturnType<typeof timelineRuntime.create>, atMs: number, kind?: string) =>
  timelineRuntime.step(frame, {
    kind: "advance",
    atMs,
    signals: kind === undefined ? [] : [{ kind, fields: {} }],
  });
const start = () => advance(timelineRuntime.create(timelineDocument.read(source)), 0, "Pull");
const project = (frame: ReturnType<typeof start>, maxRows = 100) =>
  timelineRuntime.project(frame, { horizonMs: 20_000, maxRows });

it("derives four conditional paths and one common schedule without mutating execution", () => {
  const frame = start(),
    before = JSON.stringify(frame),
    result = project(frame);
  expect(result.alternatives).toHaveLength(4);
  expect(result.alternatives.map((option) => option.rows[0]?.remainingMs)).toEqual([
    9000, 9500, 9000, 9000,
  ]);
  expect(result.rows.map((row) => row.eventId)).toEqual([
    "fight/opening/dodge/shared/common",
    "fight/end/joined",
  ]);
  expect(
    result.alternatives
      .flatMap((option) => option.rows)
      .every((row) => row.route === "unresolved" && row.originBasis === "scheduled"),
  ).toBe(true);
  expect(timelineDisplay(frame).filter((row) => row.kind === "choice")).toMatchObject([
    {
      options: [
        { id: "fight/opening/dodge/left" },
        { id: "fight/opening/dodge/right" },
        { id: "fight/opening/dodge/up" },
        { id: "fight/opening/dodge/down" },
      ],
    },
  ]);
  expect(JSON.stringify(frame)).toBe(before);
});

it("shows only the selected route using the observed origin", () => {
  const frame = advance(start(), 5100, "Right"),
    result = project(frame);
  expect(result.alternatives).toEqual([]);
  expect(result.rows.find((row) => row.eventId.endsWith("/right/hit"))).toMatchObject({
    remainingMs: 4500,
    originBasis: "observed",
    route: "selected",
  });
  expect(result.rows.filter((row) => row.eventId.includes("/shared/"))).toHaveLength(1);
});

it("keeps missing choices unresolved while a nominal anchor corrects their time", () => {
  const frame = advance(start(), 8200, "Anchor"),
    result = project(frame);
  expect(frame.phaseId).toBe("fight/opening");
  expect(result.alternatives.every((option) => option.state === "unresolved")).toBe(true);
  expect(result.alternatives[0]?.rows[0]?.remainingMs).toBe(1000);
  expect(advance(frame, 10_000).cues.some((cue) => cue.eventId.endsWith("/hit"))).toBe(false);
});

it("allocates limited alternative rows evenly and reports omitted rows", () => {
  const result = project(start(), 4);
  expect(result.alternatives.map((option) => [option.rows.length, option.omitted])).toEqual([
    [1, 1],
    [1, 1],
    [1, 1],
    [1, 1],
  ]);
  expect(result).toMatchObject({ truncated: true, reason: "maxRows" });
});

it("rejects authored preview bodies", () => {
  expect(() =>
    timelineDocument.read(source.replace("choice dodge at=5 {", "choice dodge at=5 { preview {};")),
  ).toThrow("Unsupported");
});
