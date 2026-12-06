import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const registration = encounter(loadEncounterAssets("./encounters/06-ew/dungeons/aloalo-island"));
const lala = { id: "40000001", name: "Lala" };
const self = { id: "10000001", name: "Player" };
const statice = { id: "40000002", name: "Statice" };

function createRun() {
  const run = encounterDriver(registration, "aloalo-island-test");
  run.next(combatInput.zone(1, 0, "498"));
  run.log(0, `ChangePrimaryPlayer 02:${self.id}:${self.name}`);
  run.log(0, "260 104:0:0:1:0");
  return run;
}

function marker(target: { id: string; name: string }, id: string) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

it("keeps boss and personal turns independent for Lala's two delayed mechanics", () => {
  const run = createRun();
  run.log(1000, combatInput.cast("8872", lala));
  run.log(1050, marker(lala, "01E4"));
  run.log(1100, combatInput.cast("8873", lala));
  run.log(1150, marker(self, "01EE"));
  run.log(1200, combatInput.gain("E8E", lala, self));
  expect(run.tick(1700).alerts).toMatchObject([
    { messageKey: "faceLala.left", dueMs: 1700, durationMs: 8000 },
  ]);
  expect(run.tick(2100).alerts).toMatchObject([
    { messageKey: "blightDirection", dueMs: 2100, values: { direction: "right" } },
  ]);
  run.log(2300, combatInput.cast("8873", lala));
  expect(run.tick(3300).alerts).toMatchObject([{ messageKey: "safeZone" }]);
  run.log(3400, combatInput.gain("E86", lala, self));
  expect(run.tick(6400).alerts).toMatchObject([
    { messageKey: "march.right", dueMs: 6400, durationMs: 7000 },
  ]);
});

it("counts each commonly sequenced 21/22 load once and starts a fresh chamber order", () => {
  const run = createRun();
  run.log(1000, combatInput.cast("892A", statice));
  run.log(2000, combatInput.action("8925", statice, { actionSequence: "12" }));
  run.log(
    2001,
    combatInput.action("8925", statice, {
      actionSequence: "0012",
      targetIndex: 1,
      targetCount: 2,
    }),
  );
  // The first target row of the actual misload is absent.
  run.log(2200, combatInput.action("8926", statice, { targetIndex: 1, targetCount: 2 }));
  for (const [index, ability] of ["8925", "8925", "8926", "8925"].entries()) {
    run.log(2300 + 100 * index, combatInput.action(ability, statice));
  }
  expect(run.log(3000, combatInput.cast("892B", statice)).alerts).toMatchObject([
    { messageKey: "safeChambers", values: { safe: "2, 5" } },
  ]);
  run.log(5500, combatInput.cast("892A", statice));
  for (const [index, ability] of ["8926", "8925", "8925", "8925", "8925", "8926"].entries()) {
    run.log(5600 + 100 * index, combatInput.action(ability, statice));
  }
  expect(run.log(6500, combatInput.cast("892B", statice)).alerts).toMatchObject([
    { messageKey: "safeChambers", values: { safe: "1, 6" } },
  ]);
});

it("uses a neutral reload cue when the whole first load action is missing", () => {
  const run = createRun();
  run.log(1000, combatInput.cast("892A", statice));
  for (const [index, ability] of ["8926", "8925", "8925", "8926", "8925"].entries()) {
    run.log(3000 + 1300 * index, combatInput.action(ability, statice));
  }
  expect(run.log(12000, combatInput.cast("892B", statice)).alerts).toMatchObject([
    { messageKey: "watchChambers" },
  ]);
});

function zaratan(id: string) {
  return `AddCombatant 03:${id}:Aloalo Zaratan:00:64:0000:00::12539:16538:100:100:0:0:0:0:0:0:0:0`;
}

it("warns about a Zaratan after Tidal Roar and never schedules the earlier trash add", () => {
  const run = createRun();
  const ketuduke = { id: "40000007", name: "Ketuduke" };
  run.log(1000, zaratan("40000008"));
  run.log(2000, combatInput.cast("8AA5", ketuduke));
  run.log(6000, zaratan("40000009"));
  expect(run.tick(21999).alerts).toEqual([]);
  expect(run.tick(22000).alerts).toMatchObject([{ messageKey: "behindNonBubbledZaratan" }]);
});
