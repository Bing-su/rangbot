import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/cloud_of_darkness_chaotic.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "cloud_of_darkness_chaotic.txt", source });
const { phases } = timelineDocument.read(authored);

it.each([
  ["diamond-one/opening", 0, 1, 79000],
  ["diamond-one/opening/pattern/flare", 100000, 100001, 205499],
  ["diamond-one/opening/pattern/death", 300000, 300001, 306000],
  ["diamond-one/opening/pattern/aero", 400000, 400001, 406000],
  ["diamond-one/death-aero", 500000, 500001, 594699],
  ["tiles/arena", 600000, 600001, 935200],
  ["diamond-two/opening", 935200, 935201, 991400],
  ["diamond-two/opening/pattern/flare", 1000000, 1000001, 1105499],
  ["diamond-two/opening/pattern/death", 1200000, 1200001, 1206000],
  ["diamond-two/opening/pattern/aero", 1300000, 1300001, 1306000],
  ["diamond-two/death-aero", 1400000, 1400001, 1494699],
  ["enrage/finish", 1600000, 1600001, 1612000],
])("preserves the source schedule on %s", (id, origin, first, last) => {
  expect(parsed.diagnostics).toEqual([]);
  const phase = phases.find((entry) => entry.id === id);
  if (phase === undefined) {
    throw new Error("Missing schedule " + id);
  }
  const rows: TimelineEvent[] = [];
  for (const row of parsed.rows) {
    if (row.kind !== "event" || row.atMs < first || row.atMs > last) {
      continue;
    }
    if (id.endsWith("/opening") && row.jump?.kind === "jump") {
      continue;
    }
    const transition = row.jump?.kind === "forcejump" || row.atMs === 935200;
    rows.push(transition ? { ...row, signal: undefined } : row);
  }
  scheduleMatches(rows, phase, origin);
});

it.each([
  ["diamond-one", 71200, 76200, "tiles/arena"],
  ["diamond-two", 48400, 53400, "enrage/finish"],
])(
  "preserves source branch selection and its observed and timed exits in %s",
  (diamond, flareAt, laterAt, destination) => {
    const intermediate = phases.find(({ id }) => id === diamond + "/death-aero");
    const end = phases.find(({ id }) => id === destination);
    expect(
      ["flare", "death", "aero"].map((option) => {
        const anchor = phases.find(({ id }) => id === diamond + "/opening/pattern/" + option)
          ?.enter[0];
        return [anchor?.fields.id?.values[0], anchor?.atMs, anchor?.beforeMs, anchor?.afterMs];
      }),
    ).toEqual([
      ["9E58", flareAt, 10000, 10000],
      ["9E43", laterAt, 10000, 10000],
      ["9E4C", laterAt, 10000, 10000],
    ]);
    expect(intermediate?.after).toEqual([
      { from: diamond + "/opening/pattern/death", atMs: 6000 },
      { from: diamond + "/opening/pattern/aero", atMs: 6000 },
    ]);
    expect(end?.after).toEqual([
      { from: diamond + "/opening/pattern/flare", atMs: 105500 },
      { from: diamond + "/death-aero", atMs: 94700 },
    ]);
  },
);
