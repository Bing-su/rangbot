import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/dancing_mad.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const { phases } = timelineDocument.read(authored);
const { rows, diagnostics } = parseTimeline({ path: "dancing_mad.txt", source });
const events = rows.filter((row): row is TimelineEvent => row.kind === "event");
const nativeEntryTimes = new Set([
  0, 197500, 297400, 297600, 480100, 483200, 633200, 941800, 1087700, 1213200,
]);
const visibleEntryTimes = new Set([486200, 1215300]);
const phasesInSource = [
  ["p1/fight", 0, 297400],
  ["p2/fight", 297400, 597000],
  ["p3/interlude", 597000, 633200],
  ["p3/fight", 633200, 1087700],
  ["p4/fight", 1087700, 1355600],
  ["p5/fight", 1355600, 10000000],
  ["enrage/kefka", 10000000, 11000000],
  ["p2/enrage", 11000000, 12000000],
  ["p3/both-enrage", 12000000, 13000000],
  ["p3/exdeath-enrage", 13000000, 14000000],
  ["p3/chaos-enrage", 14000000, 15000000],
] as const;

it.each(phasesInSource)(
  "preserves %s event timing, duration and clock corrections",
  (id, start, end) => {
    expect(diagnostics).toEqual([]);
    const step = phases.find((phase) => phase.id === id);
    if (step === undefined) {
      throw new Error("Missing timeline step " + id);
    }
    const phaseRows: TimelineEvent[] = [];
    for (const row of events) {
      if (row.atMs < start || row.atMs >= end || (!row.visible && nativeEntryTimes.has(row.atMs))) {
        continue;
      }
      if (visibleEntryTimes.has(row.atMs)) {
        phaseRows.push({ ...row, signal: undefined });
      } else if (
        row.name.startsWith("Fell Forces ") &&
        row.signal?.kind === "Ability" &&
        row.signal.fields.id?.join() === "C654,C653,C654"
      ) {
        // The upstream rows repeat the healer ID in place of the documented DPS hit.
        phaseRows.push({
          ...row,
          signal: { ...row.signal, fields: { ...row.signal.fields, id: ["C653", "C654", "C655"] } },
        });
      } else {
        phaseRows.push(row);
      }
    }
    scheduleMatches(phaseRows, step, start);
  },
);

it("represents the redundant phase-four enrage label with the same reachable Kefka step", () => {
  const shared = events.find(({ atMs }) => atMs === 10005000);
  const duplicate = events.find(({ atMs }) => atMs === 15005000);
  expect(duplicate).toMatchObject({
    name: shared?.name,
    durationMs: shared?.durationMs,
    signal: shared?.signal,
  });
  expect(phases.find(({ id }) => id === "enrage/kefka")?.enter.map(({ from }) => from)).toEqual([
    "p1/fight",
    "p4/fight",
    undefined,
  ]);
});
