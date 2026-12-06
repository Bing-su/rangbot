import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/dragonsongs_reprise_ultimate.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const sections = [
  ["door", 0, 500000],
  ["prison", 500000, 541500],
  ["thordan", 541500, 993100],
  ["nidhogg", 993100, 1500000],
  ["eyes", 1500000, 2000000],
  ["rescue", 2000000, 2055900],
  ["thordan-return", 2980800, 3500000],
  ["dragons", 3500000, 3809500],
  ["resentment", 3809500, 4000000],
  ["dragon-king", 4000000, 4251800],
] as const;

it("retains each schedule on its own phase clock", () => {
  const parsed = parseTimeline({ path: "dragonsongs_reprise_ultimate.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const events = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump === undefined);
  for (const [id, start, end] of sections) {
    const phase = document.phases.find((candidate) => candidate.id === `${id}/main`);
    if (phase === undefined) {
      throw new Error(`Missing Dragonsong phase ${id}`);
    }
    scheduleMatches(
      events.filter((row) => row.atMs >= start && row.atMs < end),
      phase,
      start,
    );
  }
});

function sourceEvent(
  frame: ReturnType<typeof timelineRuntime.create>,
  atMs: number,
  id: string,
  sourceName: string,
  kind = "Ability",
) {
  return advance(frame, atMs, kind, { id, source: sourceName });
}

function readPrison(checkpoint: boolean) {
  let run = timelineRuntime.create(document);
  if (!checkpoint) {
    run = sourceEvent(run, 6000, "62D4", "Ser Adelphel", "StartsUsing");
  }
  expect(run.phaseId).toBe(checkpoint ? undefined : "door/main");
  run = sourceEvent(run, 100000, "62E1", "Ser Grinnaux");
  expect(run.phaseId).toBe("prison/main");
  return run;
}

it.each([false, true])(
  "enters the first Planar Prison after door or checkpoint, checkpoint=%s",
  (checkpoint) => {
    const prison = readPrison(checkpoint);
    const next = sourceEvent(prison, 150000, "63C8", "King Thordan", "StartsUsing");
    expect(next.phaseId).toBe("thordan/main");
    expect(timelineRuntime.project(next, { horizonMs: 10000, maxRows: 15 }).rows).toContainEqual(
      expect.objectContaining({
        eventId: "thordan/main/ascalon-s-mercy-concealed-5530",
        remainingMs: 3000,
      }),
    );
  },
);

it("branches on a failed second rescue and clears the alternate forecast", () => {
  const prison = readPrison(false);
  const thordan = sourceEvent(prison, 150000, "63C8", "King Thordan", "StartsUsing");
  const nidhogg = sourceEvent(thordan, 290000, "6708", "Nidhogg");
  const eyes = sourceEvent(nidhogg, 410000, "717A", "Right Eye");
  expect(eyes.phaseId).toBe("eyes/main");
  const rescue = sourceEvent(eyes, 510000, "62E1", "Ser Grinnaux");
  expect(rescue.phaseId).toBe("rescue/main");
  expect(sourceEvent(rescue, 560000, "63C8", "King Thordan", "StartsUsing").phaseId).toBe(
    "thordan/main",
  );
  expect(sourceEvent(rescue, 552000, "6317", "Haurchefant").phaseId).toBe("thordan-return/main");
});

it("repeats the final Morn Afah sequence only after its second cast", () => {
  const run = timelineRuntime.create(document);
  const king = sourceEvent(run, 1000, "71E4", "Nidhogg");
  const first = sourceEvent(king, 249700, "6E2F", "Dragon-king Thordan");
  expect(first.phaseId).toBe("dragon-king/main");
  const enrage = sourceEvent(first, 252800, "6E2F", "Dragon-king Thordan");
  expect(enrage.phaseId).toBe("enrage/main");
  expect(
    timelineRuntime
      .project(enrage, { horizonMs: 7000, maxRows: 15 })
      .rows.map(({ remainingMs }) => remainingMs),
  ).toEqual([800, 3900, 7000]);
});
