import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/ultima-un.txt?raw";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "ultima-un.txt", source });
const sourceRows = parsed.rows.filter((row) => row.kind === "event");

function authoredStep(id: string) {
  const step = document.phases.find((phase) => phase.id === id);
  if (step === undefined) {
    throw new Error("Missing Ultima timeline step " + id);
  }
  return step;
}

// An entering action supplies its own clock. The visible source row can still be displayed.
const entryRows = new Set([450000, 650000, 900000, 1000000]);
// A clock correction window cannot open before its phase starts.
const clippedWindows = new Map([
  [100000, 1700],
  [115900, 17600],
  [810600, 13300],
  [1042700, 42700],
]);

it("parses the pinned Ultima source schedule", () => {
  expect(parsed.diagnostics).toEqual([]);
});

it.each([
  { id: "garuda/opening", origin: 0, first: 0, last: 84800 },
  { id: "titan/rotation", origin: 98300, first: 100000, last: 230600 },
  { id: "ifrit/opening", origin: 297300, first: 300000, last: 396500 },
  { id: "ifrit/vent", origin: 450000, first: 450000, last: 466000 },
  { id: "ifrit/early-eruption", origin: 466500, first: 469200, last: 506300 },
  { id: "ifrit/early-cyclone", origin: 547300, first: 550000, last: 594700 },
  { id: "ifrit/bridge", origin: 650000, first: 650000, last: 684300 },
  { id: "ifrit/late-cyclone", origin: 697300, first: 700000, last: 743900 },
  { id: "ifrit/late-eruption", origin: 797300, first: 800000, last: 838400 },
  { id: "ifrit/late-lasers", origin: 900000, first: 900000, last: 927400 },
  { id: "final/rotation", origin: 1000000, first: 1000000, last: 1141500 },
  { id: "enrage/ultima", origin: 9989300, first: 10000000, last: 10000000 },
])("preserves source rows on their own clock ($id)", ({ id, origin, first, last }) => {
  const rows = sourceRows
    .filter(({ atMs }) => atMs >= first && atMs <= last)
    .filter(({ visible, jump }) => visible || jump === undefined)
    .map((row) =>
      Object.assign({}, row, {
        signal: row.jump !== undefined || entryRows.has(row.atMs) ? undefined : row.signal,
        beforeMs: clippedWindows.get(row.atMs) ?? row.beforeMs,
      }),
    );
  expect(rows.length).toBeGreaterThan(0);
  scheduleMatches(rows, authoredStep(id), origin);
});

it.each([
  ["opening", 297300, 385200, "early-cyclone", 547300],
  ["opening", 297300, 385900, "vent", 450000],
  ["early-eruption", 466500, 492700, "early-cyclone", 547300],
  ["early-eruption", 466500, 495800, "bridge", 650000],
  ["early-cyclone", 547300, 577400, "early-eruption", 466500],
  ["early-cyclone", 547300, 580400, "bridge", 650000],
  ["bridge", 650000, 669900, "late-cyclone", 697300],
  ["bridge", 650000, 671000, "late-eruption", 797300],
  ["bridge", 650000, 678000, "late-lasers", 900000],
  ["late-cyclone", 697300, 727300, "late-eruption", 797300],
  ["late-cyclone", 697300, 732000, "late-lasers", 900000],
  ["late-eruption", 797300, 825100, "late-cyclone", 697300],
  ["late-eruption", 797300, 829800, "late-lasers", 900000],
  ["late-lasers", 900000, 912300, "late-eruption", 797300],
  ["late-lasers", 900000, 913200, "late-cyclone", 697300],
] as const)(
  "preserves the Ifrit edge from %s (origin %s, signal row %s) to %s",
  (predecessor, origin, time, destination, target) => {
    const row = sourceRows.find(({ atMs }) => atMs === time);
    expect(row?.jump?.target).toBe(target);
    const entry = authoredStep("ifrit/" + destination).enter.find(
      ({ from }) => from?.includes("ifrit/" + predecessor) === true,
    );
    if (entry === undefined || row?.signal === undefined) {
      throw new Error("Missing Ifrit route with source signal");
    }
    const atMs = time - origin;
    expect(authoredSignal(entry)).toEqual({
      ...row.signal,
      atMs,
      beforeMs: Math.min(atMs, row.beforeMs),
      afterMs: row.afterMs,
    });
    expect(entry.resumeAtMs ?? 0).toBe(0);
  },
);
