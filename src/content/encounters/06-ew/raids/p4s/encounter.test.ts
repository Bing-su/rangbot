import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });
const registration = encounter(loadEncounterAssets("./encounters/06-ew/raids/p4s"));
const boss = { id: "40000001", name: "Hesperos" };
const player = { id: "10000001", name: "Player" };
const partner = { id: "10000002", name: "Partner" };

function enter() {
  const run = encounterDriver(registration, "p4s");
  run.next({ kind: "zoneSnapshot", zoneId: "3F1", elapsedMs: 0 });
  run.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  return run;
}

it.each([
  {
    firstEffectAt: 23200,
    firstTarget: player,
    firstAlerts: [{ messageKey: "roleTethers", values: { role: "dps" } }],
    lateAlerts: [],
  },
  {
    firstEffectAt: 23200,
    firstTarget: { id: "10000003", name: "Unknown" },
    firstAlerts: [],
    lateAlerts: [{ messageKey: "roleTethers", values: { role: "dps" } }],
  },
  {
    firstEffectAt: 33501,
    firstTarget: player,
    firstAlerts: [{ messageKey: "roleTethers", values: { role: "dps" } }],
    lateAlerts: [],
  },
])("keeps Bloodrake rounds separate at $firstEffectAt for $firstTarget.name", (scenario) => {
  const run = enter();
  run.next({ kind: "playerSnapshot", playerId: player.id, job: jobIds.PLD, elapsedMs: 2 });
  const partnerJob = jobIds.DRG.toString(16).padStart(2, "0");
  run.log(
    3,
    `AddCombatant 03:${partner.id}:${partner.name}:${partnerJob}:5A:0000:00::0:0:100:100:0:0:0:0:100:100:0:0`,
  );
  const cast = combatInput.cast("69D8", boss, undefined, { castTimeSeconds: 5 });
  run.log(18200, cast);
  const secondCastAt = 33500;
  if (scenario.firstEffectAt > secondCastAt) {
    run.log(secondCastAt, cast);
  }
  const first = {
    actionSequence: "1A",
    targetIndex: 1,
    targetCount: 4,
    target: scenario.firstTarget,
  };
  expect(
    run.log(scenario.firstEffectAt, combatInput.action("69D8", boss, first)).alerts,
  ).toMatchObject(scenario.firstAlerts);
  if (scenario.firstEffectAt < secondCastAt) {
    run.log(secondCastAt, cast);
  }
  expect(
    run.log(
      38500,
      combatInput.action("69D8", boss, {
        actionSequence: "1B",
        targetIndex: 1,
        targetCount: 4,
        target: partner,
      }),
    ).alerts,
  ).toMatchObject([{ messageKey: "roleDebuffs", values: { role: "supports" } }]);
  expect(
    run.log(
      38501,
      combatInput.action("69D8", boss, {
        ...first,
        actionSequence: "001a",
        targetIndex: 2,
        target: player,
      }),
    ).alerts,
  ).toMatchObject(scenario.lateAlerts);
  expect(run.log(38502, combatInput.gain("AF2", boss, player, "00", 10)).alerts).toEqual([]);
});

it.each([
  ["69FD", "northCape"],
  ["69FF", "eastCape"],
  ["69FE", "southCape"],
  ["6A00", "westCape"],
])("announces Cape %s as Info and its knockback as Alert", (abilityId, messageKey) => {
  const run = enter();
  const cast = combatInput.cast(abilityId, boss, undefined, { castTimeSeconds: 7 });
  expect(run.log(129000, cast).alerts).toMatchObject([{ messageKey, severity: "info" }]);
  expect(run.tick(130999).alerts).toEqual([]);
  expect(run.tick(131000).alerts).toMatchObject([
    { messageKey: "global.knockback", severity: "alert" },
  ]);
});

it("keeps both Well Pinax schedules, even when the second cape consumes their shared flag", () => {
  const run = enter();
  const cast = () => combatInput.cast("69D6", boss, undefined, { castTimeSeconds: 8 });
  expect(run.log(110000, cast()).alerts).toMatchObject([{ messageKey: "well", severity: "info" }]);
  expect(run.tick(112999).alerts).toEqual([]);
  expect(run.tick(113000).alerts).toMatchObject([
    { messageKey: "middleKnockback", severity: "info", durationMs: 5000 },
  ]);
  expect(run.log(120000, cast()).alerts).toMatchObject([
    { messageKey: "wellShift", severity: "info" },
  ]);
  run.log(122000, combatInput.cast("69FD", boss, undefined, { castTimeSeconds: 8 }));
  expect(run.tick(125599).alerts).toEqual([]);
  expect(run.tick(125600).alerts).toMatchObject([
    { messageKey: "global.knockback", severity: "alert", durationMs: 2400 },
  ]);
});

it("reminds the local Curtain Call group two after the second break duration", () => {
  const run = enter();
  run.log(430000, combatInput.cast("6A36", boss));
  expect(run.log(431000, combatInput.gain("AF4", boss, player, "00", 22)).alerts).toMatchObject([
    { messageKey: "curtainGroup", severity: "info", values: { num: 2 } },
  ]);
  run.log(435000, combatInput.gain("B7D", boss, partner, "00", 4));
  expect(run.tick(439000).alerts).toEqual([]);
  run.log(440000, combatInput.gain("B7D", boss, partner, "00", 4));
  expect(run.tick(443999).alerts).toEqual([]);
  expect(run.tick(444000).alerts).toMatchObject([
    { messageKey: "curtainGroup", severity: "info", values: { num: 2 } },
  ]);
});

it("does not reuse a prior act's tether color", () => {
  const run = enter();
  run.log(100, combatInput.cast("6EB4", boss));
  run.log(101, `TargetIcon 1B:${player.id}:${player.name}:0000:0000:012F:0000:0000:0000`);
  const tether = (from = partner) =>
    `Tether 23:${from.id}:${from.name}:${player.id}:${player.name}:0000:0000:00AC:0:0:0`;
  expect(run.log(102, tether()).alerts).toMatchObject([
    { messageKey: "orangePartner", values: { player: partner.name } },
  ]);
  run.log(200, combatInput.cast("6EB6", boss));
  expect(run.log(210, tether(boss)).alerts).toEqual([]);
  expect(run.tick(1500).alerts).toEqual([]);
});
