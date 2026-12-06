import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Themis" };
const darkAdd = { id: "40000002", name: "Illusory Themis" };
const lightAdd = { id: "40000003", name: "Illusory Themis" };
const player = { id: "10000001", name: "Player" };
const buddy = { id: "10000002", name: "Buddy" };
const alpha = { id: "10000003", name: "Alpha" };
const beta = { id: "10000004", name: "Beta" };
const registered = encounter(loadEncounterAssets("./encounters/06-ew/raids/p11s"));

function pull() {
  const run = encounterDriver(registered, "p11s");
  run.next({ kind: "zoneSnapshot", zoneId: "480", elapsedMs: 0 });
  run.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  return run;
}

function tether(id: string, source: typeof boss, target: typeof player) {
  return `Tether 23:${source.id}:${source.name}:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function marker(id: string, targetId: string, target: string) {
  return `TargetIcon 1B:${targetId}:${target}:0000:0000:${id}:0000:0000:0000`;
}

it.each([true, false])(
  "uses the dark tether at the 5.7s ruling, light tether present=%s",
  (hasLightTether) => {
    const run = pull();
    run.log(90000, combatInput.cast("8219", boss));
    run.log(93000, tether("00F9", darkAdd, player));
    if (hasLightTether) {
      run.log(93100, tether("00F9", lightAdd, buddy));
    }
    expect(run.log(95000, combatInput.cast("87D1", darkAdd)).alerts).toEqual([]);
    expect(run.tick(100699).alerts).toEqual([]);
    expect(run.tick(100700).alerts).toMatchObject([
      { messageKey: "tankTether", severity: "alarm" },
    ]);
    run.log(200000, combatInput.cast("81FE", boss));
    expect(run.log(201000, combatInput.cast("87D1", darkAdd)).alerts).toMatchObject([
      { messageKey: "partyStack", severity: "alert" },
    ]);
  },
);

it("collects both near pairs before warning for the local Dark and Light assignment", () => {
  const run = pull();
  run.log(210000, combatInput.cast("81FE", boss));
  run.log(211000, combatInput.gain("DE3", boss, player));
  run.log(211100, tether("00F0", buddy, player));
  run.log(211200, tether("00F1", alpha, beta));
  expect(run.tick(211599).alerts).toEqual([]);
  expect(run.tick(211600).alerts).toMatchObject([
    { messageKey: "lightNear", values: { player: "Buddy", role: "unknown" } },
    { messageKey: "otherNear", values: { player1: "Alpha", player2: "Beta" } },
  ]);
  run.log(211700, tether("00F0", buddy, player));
  expect(run.tick(212200).alerts).toEqual([]);
});

it("orders Lightstream cylinders by actor ID after calibrating the marker offset", () => {
  const run = pull();
  run.log(100, marker("01FB", buddy.id, buddy.name));
  expect(run.log(15000, marker("00BD", "40000103", "Arcane Cylinder")).alerts).toEqual([]);
  expect(run.log(15010, marker("00BC", "40000101", "Arcane Cylinder")).alerts).toEqual([]);
  expect(run.log(15020, marker("00BC", "40000102", "Arcane Cylinder")).alerts).toMatchObject([
    { messageKey: "global.direction.NW" },
  ]);
});

it("clears an incomplete cylinder set when Lightstream resolves", () => {
  const run = pull();
  const cylinder = { id: "40000011", name: "Arcane Cylinder" };
  run.log(100, marker("01FB", player.id, player.name));
  run.log(225000, marker("00BC", cylinder.id, cylinder.name));
  run.log(225100, marker("00BC", "40000012", cylinder.name));
  run.log(
    233200,
    combatInput.action("8207", cylinder, { target: player, targetIndex: 1, targetCount: 2 }),
  );
  expect(run.log(585000, marker("00BD", "40000015", cylinder.name)).alerts).toEqual([]);
  expect(run.log(585100, marker("00BD", "40000013", cylinder.name)).alerts).toEqual([]);
  expect(run.log(585200, marker("00BC", "40000014", cylinder.name)).alerts).toMatchObject([
    { messageKey: "global.direction.W" },
  ]);
  expect(run.failures).toEqual([]);
});
