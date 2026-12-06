import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Zeromus" };
const document = timelineDocument.read(authored);

function enter() {
  const run = encounterDriver(
    encounter(loadEncounterAssets("./encounters/06-ew/trials/zeromus-ex")),
    "zeromus-ex",
  );
  run.next({ kind: "zoneSnapshot", zoneId: "491", elapsedMs: 0 });
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  return run;
}
function marker(id: string, actor: string, name: string) {
  return `TargetIcon 1B:${actor}:${name}:0000:0000:${id}:0000:0000:0000`;
}

it("restarts the Nostalgia loop at the observed or forced deadline", () => {
  const rift = advance(timelineRuntime.create(document), 400000, "StartsUsing", {
    id: "8C0D",
    source: boss.name,
  });
  expect(rift.phaseId).toBe("fight/rift");
  expect(advance(rift, 514699).phaseId).toBe("fight/rift");
  const loop = advance(rift, 510000, "Ability", { id: "8B6B", source: boss.name });
  expect(loop.phaseId).toBe("fight/nostalgia");
  expect(timelineRuntime.project(loop, { horizonMs: 1000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/nostalgia/bury-1-10239", remainingMs: 800 }),
  );
  expect(advance(rift, 514700).phaseId).toBe("fight/nostalgia");
});

it("uses the actual Dark Beckons target when both buster markers arrive first", () => {
  const run = enter();
  run.log(1000, marker("016C", "10000004", "TankOne"));
  run.log(1001, marker("016C", "10000005", "TankTwo"));
  expect(run.log(1120, marker("003E", "10000002", "StackTarget")).alerts).toContainEqual(
    expect.objectContaining({
      messageKey: "global.stackOnPlayer",
      values: { player: "StackTarget" },
    }),
  );
});

it("switches stack marker behavior on the surviving Rend the Rift impact", () => {
  const run = enter();
  run.log(1000, combatInput.action("8C0D", boss));
  expect(run.log(3000, marker("003E", "10000002", "StackTarget")).alerts).toContainEqual(
    expect.objectContaining({ messageKey: "global.stackMarker" }),
  );
});

it("retains the first observed Sable Thread targets and ignores a previous cast's later row", () => {
  const run = enter();
  const player = { id: "10000001", name: "Player" };
  const other = { id: "10000002", name: "Other" };
  expect(
    run.log(
      1000,
      combatInput.action("8AEF", boss, {
        target: player,
        actionSequence: "A1",
        targetIndex: 1,
        targetCount: 2,
      }),
    ).alerts,
  ).toMatchObject([{ messageKey: "lineStackOnYou", values: { count: 6 } }]);
  expect(
    run.log(2000, combatInput.action("8AEF", boss, { target: other, actionSequence: "A2" })).alerts,
  ).toMatchObject([{ messageKey: "lineStackOn", values: { count: 7, player: other.name } }]);
  const trailing = combatInput.action("8AEF", boss, {
    target: other,
    actionSequence: "0000a1",
    targetIndex: 0,
    targetCount: 2,
  });
  expect(run.log(2001, trailing).alerts).toEqual([]);
});

it("alarms the local player to stop all actions three seconds before Acceleration Bomb expires", () => {
  const run = enter();
  const player = { id: "10000001", name: "Player" };
  const other = { id: "10000002", name: "Other" };
  run.log(1000, combatInput.gain("A61", boss, other, "00", 10));
  run.log(2000, combatInput.gain("A61", boss, player, "00", 10));
  expect(run.tick(8999).alerts).toEqual([]);
  expect(run.tick(9000).alerts).toMatchObject([
    { messageKey: "global.stopEverything", severity: "alarm" },
  ]);
});
