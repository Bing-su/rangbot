import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/r12s.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authoredTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authoredTimeline);
const definitions = timelinePlan.definitions(document);
const parsed = parseTimeline({ path: "r12s.txt", source: sourceTimeline });
const sourceRows = parsed.rows.filter((row) => row.kind === "event");
// Each source virtual clock maps to one owned runtime phase; jump behavior has runtime tests.
const sections = [
  ["p1/opening", 0, 0, 342599],
  ["p1/opening/dodge-1/scourge-left", 442600, 442600, 464400],
  ["p1/opening/dodge-1/scourge-right", 540600, 540600, 562400],
  ["p1/opening/dodge-1/raptor-left", 641100, 641100, 662900],
  ["p1/opening/dodge-1/raptor-right", 742700, 742700, 764500],
  ["p1/slaughtershed-2", 864400, 864400, 871500],
  ["p1/slaughtershed-2/dodge-2/scourge-left", 971600, 971600, 993300],
  ["p1/slaughtershed-2/dodge-2/scourge-right", 1069900, 1069900, 1091700],
  ["p1/slaughtershed-2/dodge-2/raptor-left", 1171500, 1171500, 1193300],
  ["p1/slaughtershed-2/dodge-2/raptor-right", 1271500, 1271500, 1293300],
  ["p1/slaughtershed-3", 1393300, 1393300, 1400400],
  ["p1/slaughtershed-3/dodge-3/scourge-left", 1498800, 1498800, 1546700],
  ["p1/slaughtershed-3/dodge-3/scourge-right", 1600400, 1600400, 1646700],
  ["p1/slaughtershed-3/dodge-3/raptor-left", 1700400, 1700400, 1746700],
  ["p1/slaughtershed-3/dodge-3/raptor-right", 1800400, 1800400, 1846700],
  ["p1/enrage-alt", 1926500, 1926500, 1931500],
  ["p1/enrage-cast", 2027700, 2027700, 2036800],
  ["p1/enrage-impact", 2036700, 2036700, 2117700],
  ["p1/transition", 2036800, 2036800, 2117700],
  ["p2/start", 3000500, 3015700, 3015700],
  ["p2/opening-cast", 3010700, 3015700, 3015700],
  ["p2/main", 3015700, 3015700, 3552300],
] as const;

function signature(signal: (typeof definitions)[number]["syncs"][number]) {
  return {
    kind: signal.kind,
    atMs: signal.atMs,
    beforeMs: signal.beforeMs,
    afterMs: signal.afterMs,
    fields: Object.fromEntries(
      Object.entries(signal.fields).map(([key, pattern]) => [key, pattern.values]),
    ),
  };
}

it.each(sections)(
  "preserves every %s row, duration and visible sync",
  (phaseId, base, start, end) => {
    expect(parsed.diagnostics).toEqual([]);
    const rows = sourceRows.filter((row) => row.atMs >= start && row.atMs <= end);
    const expected = rows
      .filter(
        (row) =>
          row.visible &&
          // The successful transition omits the simultaneous enrage hit, but keeps untargetability.
          !(phaseId === "p1/transition" && row.signal?.fields.id?.includes("B53A") === true),
      )
      .map((row) => ({
        name: row.name,
        atMs: row.atMs - base,
        durationMs: row.durationMs,
        syncs:
          row.signal === undefined
            ? []
            : [
                {
                  ...row.signal,
                  atMs: row.atMs - base,
                  beforeMs: row.beforeMs,
                  afterMs: row.afterMs,
                },
              ],
      }));
    const prefix = `${phaseId}/`;
    const actual = document.phases
      .find((phase) => phase.id === phaseId)
      ?.events.filter(
        (event) =>
          (event.id.startsWith(prefix) && !event.id.slice(prefix.length).includes("/")) ||
          (event.shared && phaseId.includes("/dodge-")),
      );
    expect(
      actual?.map((event) => ({
        name: event.name,
        atMs: event.atMs,
        durationMs: event.durationMs,
        syncs: event.syncs.map(signature),
      })),
    ).toEqual(expected);
  },
);

it.each(sections.filter(([id]) => id !== "p1/slaughtershed-2" && id !== "p1/slaughtershed-3"))(
  "preserves every %s hidden sync",
  (phaseId, base, start, end) => {
    const rows = sourceRows.filter((row) => row.atMs >= start && row.atMs <= end);
    const expected = rows
      .filter((row) => !row.visible && row.signal !== undefined && row.jump === undefined)
      .map((row) => ({
        kind: row.signal?.kind,
        fields: row.signal?.fields,
        atMs: row.atMs - base,
        beforeMs: row.beforeMs,
        afterMs: row.afterMs,
      }));
    expect(
      document.phases
        .find((phase) => phase.id === phaseId)
        ?.syncs.map((sync) => signature(sync.signal)),
    ).toEqual(expected);
  },
);

it("accounts for every authored phase in the source comparison", () => {
  expect(new Set(document.phases.map((phase) => phase.id))).toEqual(
    new Set(sections.map(([id]) => id)),
  );
});

it("accounts for source preview copies replaced by shared rows, alternatives and joins", () => {
  const visible = sourceRows.filter((row) => row.visible);
  expect(visible).toHaveLength(347);
  const previews = visible.filter(
    (row) => !sections.some(([, , start, end]) => row.atMs >= start && row.atMs <= end),
  );
  expect(previews.map((row) => [row.atMs, row.name])).toEqual([
    [349600, "Dramatic Lysis x4"],
    [349600, "Fourth-wall Fusion"],
    [350000, "Burst"],
    [355100, "Serpentine Scourge/Raptor Knuckles?"],
    [356100, "Serpentine Scourge/--knockback--?"],
    [359800, "Serpentine Scourge/Raptor Knuckles?"],
    [360800, "Serpentine Scourge/--knockback--?"],
    [367400, "Slaughtershed 2 (castbar)"],
    [369800, "Slaughtershed 2"],
    [878500, "Dramatic Lysis x4"],
    [878500, "Fourth-wall Fusion"],
    [878900, "Burst"],
    [884000, "Serpentine Scourge/Raptor Knuckles?"],
    [884800, "Serpentine Scourge/--knockback--?"],
    [888600, "Serpentine Scourge/Raptor Knuckles?"],
    [889400, "Serpentine Scourge/--knockback--?"],
    [896300, "Slaughtershed 3 (castbar)"],
    [898700, "Slaughtershed 3"],
    [1407400, "Dramatic Lysis x4"],
    [1407400, "Fourth-wall Fusion"],
    [1407800, "Burst"],
    [1412900, "Serpentine Scourge/Raptor Knuckles?"],
    [1413900, "Serpentine Scourge/--knockback--?"],
    [1417600, "Serpentine Scourge/Raptor Knuckles?"],
    [1418600, "Serpentine Scourge/--knockback--?"],
    [1431500, "The Fixer (Enrage)?"],
    [1436700, "Refreshing Overkill (Enrage)?"],
  ]);
});

it.each([
  ["p1/slaughtershed-2", 864400, [878500, 878900]],
  ["p1/slaughtershed-3", 1393300, [1407800]],
] as const)("keeps %s pre-selection shared actions as hidden syncs", (phaseId, base, times) => {
  const expected = sourceRows
    .filter((row) => (times as readonly number[]).includes(row.atMs) && row.signal !== undefined)
    .map((row) => ({
      kind: row.signal?.kind,
      fields: row.signal?.fields,
      atMs: row.atMs - base,
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
    }));
  expect(
    document.phases
      .find((phase) => phase.id === phaseId)
      ?.syncs.map((sync) => signature(sync.signal)),
  ).toEqual(expected);
});
