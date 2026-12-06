import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import original from "$project/tests/fixtures/cactbot/p1s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const source = "Erichthonios";

function pull() {
  return advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
}

function visible(frame: ReturnType<typeof advance>, id: string, remainingMs: number) {
  const forecast = timelineRuntime.project(frame, { horizonMs: 120000, maxRows: 100 }).rows;
  expect(forecast).toContainEqual(expect.objectContaining({ eventId: id, remainingMs }));
}

it.each([
  {
    route: "time-first",
    id: "661C",
    first: "pitiless-flail-of-grace-pitiless-flail-of-purgation-6251",
    delay: 7300,
    join: 485500,
  },
  { route: "aetherial-first", id: "6625", first: "aetherchain-10219", delay: 11100, join: 484300 },
])(
  "keeps the $route offsets and rejoins on Warder's Wrath",
  ({ route, id, first, delay, join }) => {
    const branch = advance(pull(), 417800, "Ability", { id, source });
    visible(branch, `fight/opening/shackles/${route}/${first}`, delay);
    const final = advance(branch, join, "Ability", { id: "662A", source });
    expect(final.phaseId).toBe("fight/final");
    visible(final, "fight/final/powerful-fire-powerful-light-10986", 21300);
  },
);

it("keeps both paths conditional when the ordering effect is outside the source window", () => {
  const unmatched = advance(pull(), 397799, "Ability", { id: "661C", source });
  const forecast = timelineRuntime.project(unmatched, { horizonMs: 120000, maxRows: 100 });
  expect(forecast.alternatives.map(({ optionId }) => optionId)).toEqual([
    "fight/opening/shackles/time-first",
    "fight/opening/shackles/aetherial-first",
  ]);
});

it.each([false, true])("rejoins after the final Warder's Wrath, omitted=%s", (omitted) => {
  let frame = advance(pull(), 417800, "Ability", { id: "661C", source });
  frame = advance(frame, 441900, "Ability", { id: "662A", source });
  frame = advance(frame, 449100, "Ability", { id: "65F5", source });
  expect(frame.phaseId).toBe("fight/opening/shackles/time-first");
  frame = advance(frame, 453900, "Ability", { id: "6625", source });
  frame = advance(frame, 474200, "Ability", { id: "661B", source });
  if (!omitted) {
    frame = advance(frame, 485500, "Ability", { id: "662A", source });
  }
  expect(frame.phaseId).toBe(omitted ? "fight/opening/shackles/time-first" : "fight/final");
  const final = advance(frame, 492700, "Ability", { id: "65F5", source });
  expect(final.phaseId).toBe("fight/final");
  visible(final, "fight/final/powerful-fire-powerful-light-10986", 14100);
  expect(
    timelineRuntime.project(final, { horizonMs: 120000, maxRows: 100 }).rows,
  ).not.toContainEqual(expect.objectContaining({ eventId: "fight/final/warder-s-wrath-10773" }));
});

it("retains the pinned source schedules between observed transitions", () => {
  const parsed = parseTimeline({ path: "p1s.txt", source: original });
  expect(parsed.diagnostics).toEqual([]);
  const events = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0);
  const sections = [
    { id: "fight/opening", start: 0, end: 417800 },
    { id: "fight/opening/shackles/time-first", start: 617800, end: 685500 },
    { id: "fight/opening/shackles/aetherial-first", start: 1010800, end: 1077300 },
    { id: "fight/final", start: 1077300, end: Infinity },
  ];
  for (const { id, start, end } of sections) {
    const phase = document.phases.find((candidate) => candidate.id === id);
    if (phase === undefined) {
      throw new Error(`Missing P1S section ${id}`);
    }
    const rows = events.filter(({ atMs }) => atMs >= start && atMs < end);
    const [head, ...tail] = rows;
    const expected =
      start > 0 && head?.atMs === start ? [{ ...head, signal: undefined }, ...tail] : rows;
    scheduleMatches(expected, phase, start);
  }
});
