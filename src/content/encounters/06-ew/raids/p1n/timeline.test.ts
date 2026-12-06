import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p1n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const sourceSchedule = parseTimeline({ path: "p1n.txt", source });
const center = { id: "65F5", source: "Erichthonios" };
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
    rows.filter(({ atMs }) => atMs < 188300),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 188300)
      .flatMap((row) =>
        row.atMs === 188300 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    188300,
  );
  const sourceJump = rows.find(({ atMs }) => atMs === 360000);
  expect(sourceJump?.jump).toEqual({ kind: "jump", target: 188300 });
  expect(rotation.enter.map(authoredSignal)).toEqual([
    {
      kind: "Ability",
      fields: { id: ["65F5"], source: ["Erichthonios"] },
      atMs: 188300,
      beforeMs: 2500,
      afterMs: 2500,
    },
    {
      kind: "Ability",
      fields: { id: ["65F5"], source: ["Erichthonios"] },
      atMs: 171700,
      beforeMs: 50000,
      afterMs: 50000,
    },
  ]);
});

it("follows the late center action and resets the current rotation only once", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const firstRotation = advance(pull, 188300, "Ability", center);
  const intermediate = advance(firstRotation, 232900, "Ability", center);
  expect(intermediate.serial).toBe(firstRotation.serial);
  const nextRotation = advance(intermediate, 365000, "Ability", center);
  const afterDuplicate = advance(nextRotation, 365100, "Ability", center);
  expect(afterDuplicate.serial).toBe(nextRotation.serial);
  const projection = timelineRuntime.project(afterDuplicate, { horizonMs: 12000, maxRows: 20 });
  expect(projection.rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/rotation/aetherflail-left-aetherflail-right-1987",
      remainingMs: 10300,
    }),
  );
  const wipe = advance(afterDuplicate, 366000, "ActorControl", { command: "4000000F" });
  expect(wipe.running).toBe(false);
  const restart = advance(wipe, 370000, "InCombat", combat);
  expect(timelineRuntime.project(restart, { horizonMs: 18000, maxRows: 20 }).rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/opening/gaoler-s-flail-left-gaoler-s-flail-right-174",
      remainingMs: 17400,
    }),
  );
});

it("forecasts only the eight trailing attacks if the repeat observation never comes", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const tail = advance(pull, 360100);
  const projection = timelineRuntime.project(tail, { horizonMs: 100000, maxRows: 20 });
  expect(projection.rows.map(({ remainingMs }) => remainingMs)).toEqual([
    10200, 10300, 21300, 21400, 25800, 31100, 38200, 44400,
  ]);
  expect(advance(timelineRuntime.create(document), 360000, "Ability", center).running).toBe(false);
});
