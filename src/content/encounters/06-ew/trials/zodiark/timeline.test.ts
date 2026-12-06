import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/zodiark.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const combat = { inGameCombat: "1", isGameEntering: "1" };
const boss = "Zodiark";
const trimorphos = { id: "67C2", source: boss };

it("preserves Zodiark's source rows, windows and conditional repeat", () => {
  const parsed = parseTimeline({ path: "zodiark.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0);
  const [opening, rotation] = document.phases;
  if (opening === undefined || rotation === undefined) {
    throw new Error("Expected Zodiark's opening and rotation");
  }
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 479000),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 479000)
      .flatMap((row) =>
        row.atMs === 479000 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    479000,
  );
  expect(rotation.enter.map(authoredSignal)).toEqual([
    {
      kind: "StartsUsing",
      fields: { id: ["67C2"], source: [boss] },
      atMs: 479000,
      beforeMs: 2500,
      afterMs: 2500,
    },
    {
      kind: "StartsUsing",
      fields: { id: ["67C2"], source: [boss] },
      atMs: 114500,
      beforeMs: 50000,
      afterMs: 50000,
    },
  ]);
});

it("can recover at Complete Control while rejecting an ambiguous late Trimorphos", () => {
  const waiting = timelineRuntime.create(document);
  expect(advance(waiting, 100, "StartsUsing", trimorphos).running).toBe(false);
  const recovered = advance(waiting, 120, "StartsUsing", { id: "6734", source: boss });
  expect(timelineRuntime.project(recovered, { horizonMs: 6000, maxRows: 8 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/opening/complete-control-1496", remainingMs: 5000 }),
  );
  const ended = advance(recovered, 220, "InCombat", { isGameLeaving: "1" });
  expect(ended.running).toBe(false);
  const restarted = advance(ended, 500, "InCombat", combat);
  expect(timelineRuntime.project(restarted, { horizonMs: 13000, maxRows: 8 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/opening/kokytos-111", remainingMs: 11100 }),
  );
});

it("uses the late Trimorphos observation once and keeps the source tail if it is missed", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const rotation = advance(pull, 479000, "StartsUsing", trimorphos);
  const withoutRepeat = advance(rotation, 593600);
  const tail = timelineRuntime.project(withoutRepeat, { horizonMs: 45000, maxRows: 12 }).rows;
  expect(tail.at(-1)).toMatchObject({ eventId: "fight/rotation/algedon-6320", remainingMs: 38400 });
  const repeated = advance(rotation, 595000, "StartsUsing", trimorphos);
  const duplicate = advance(repeated, 595050, "StartsUsing", trimorphos);
  expect(duplicate.serial).toBe(repeated.serial);
  const prediction = timelineRuntime.project(duplicate, { horizonMs: 60000, maxRows: 20 }).rows;
  expect(prediction).toContainEqual(
    expect.objectContaining({ eventId: "fight/rotation/algedon-5175", remainingMs: 38450 }),
  );
});
