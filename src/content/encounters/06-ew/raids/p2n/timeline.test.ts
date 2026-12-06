import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p2n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const sourceSchedule = parseTimeline({ path: "p2n.txt", source });
const center = { id: "6835", source: "Hippokampos" };
const combat = { inGameCombat: "1", isGameEntering: "1" };

it("preserves source rows, including the tail used if the repeat signal is missed", () => {
  expect(sourceSchedule.diagnostics).toEqual([]);
  const [opening, rotation] = document.phases;
  if (opening === undefined || rotation === undefined) {
    throw new Error("Expected an opening and a rotation");
  }
  const rows = sourceSchedule.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0);
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 201000),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 201000)
      .flatMap((row) =>
        row.atMs === 201000 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    201000,
  );
  const sourceJump = rows.find(({ atMs }) => atMs === 392300);
  expect(sourceJump?.jump).toEqual({ kind: "jump", target: 201000 });
  expect(rotation.enter.map(authoredSignal)).toEqual([
    {
      kind: "Ability",
      fields: { id: ["6835"], source: ["Hippokampos"] },
      atMs: 201000,
      beforeMs: 2500,
      afterMs: 2500,
    },
    {
      kind: "Ability",
      fields: { id: ["6835"], source: ["Hippokampos"] },
      atMs: 191300,
      beforeMs: 50000,
      afterMs: 50000,
    },
  ]);
});

it("follows the late center action and resets the current rotation only once", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const firstRotation = advance(pull, 201000, "Ability", center);
  const intermediate = advance(firstRotation, 318900, "Ability", center);
  expect(intermediate.serial).toBe(firstRotation.serial);
  const nextRotation = advance(intermediate, 396000, "Ability", center);
  const afterDuplicate = advance(nextRotation, 396100, "Ability", center);
  expect(afterDuplicate.serial).toBe(nextRotation.serial);
  const projection = timelineRuntime.project(afterDuplicate, { horizonMs: 12000, maxRows: 20 });
  expect(projection.rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/rotation/sewage-deluge-2086",
      remainingMs: 7500,
    }),
  );
  const wipe = advance(afterDuplicate, 397000, "ActorControl", { command: "4000000F" });
  expect(wipe.running).toBe(false);
  const restart = advance(wipe, 400000, "InCombat", combat);
  expect(timelineRuntime.project(restart, { horizonMs: 18000, maxRows: 20 }).rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/opening/murky-depths-143",
      remainingMs: 14300,
    }),
  );
});

it("forecasts only the four trailing attacks if the repeat observation never comes", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const tail = advance(pull, 392400);
  const projection = timelineRuntime.project(tail, { horizonMs: 100000, maxRows: 20 });
  expect(projection.rows.map(({ remainingMs }) => remainingMs)).toEqual([
    7300, 25800, 33700, 49400,
  ]);
  expect(advance(timelineRuntime.create(document), 392300, "Ability", center).running).toBe(false);
});
