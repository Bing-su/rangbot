import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Kokytos" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const northOrb = { id: "40000002", name: "Ball of Levin" };
const eastOrb = { id: "40000003", name: "Ball of Levin" };
function run() {
  const assets = loadEncounterAssets("./encounters/06-ew/raids/p9s");
  const driver = encounterDriver(encounter(assets), "p9s");
  driver.next({ kind: "zoneSnapshot", zoneId: "47C", elapsedMs: 0 });
  driver.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  return driver;
}

function marker(id: string, target = player) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function orb(actor: typeof northOrb, x: number, y: number) {
  return `AddCombatant 03:${actor.id}:${actor.name}:00:5A:0000:00::0:0:100:100:0:0:0:0:${x}:${y}:0:0`;
}

it.each([
  ["8167", "outThenBack", "inAndBack"],
  ["8168", "inThenBack", "inAndBack"],
  ["8169", "outThenFront", "inAndFront"],
  ["816A", "inThenFront", "inAndFront"],
])("uses Combination %s to call the cast and following Roundhouse", (ability, cast, followup) => {
  const fight = run();
  expect(fight.log(180000, combatInput.cast(ability, boss)).alerts).toMatchObject([
    { messageKey: cast, dueMs: 180000 },
  ]);
  expect(fight.log(186000, combatInput.action("8238", boss)).alerts).toMatchObject([
    { messageKey: followup, dueMs: 186000 },
  ]);
});

it.each([true, false])(
  "uses the first two observed Levin orbs when both are available (%s)",
  (both) => {
    const fight = run();
    fight.log(100, marker("01D4", other));
    fight.log(180000, orb(northOrb, 100, 80));
    fight.log(180001, orb(eastOrb, 120, 100));
    fight.log(181000, combatInput.cast("817D", boss));
    fight.log(181010, marker("004F", northOrb));
    if (both) {
      fight.log(181020, marker("0051", eastOrb));
    }
    expect(fight.tick(182499).alerts).toEqual([]);
    const expected = both
      ? [{ messageKey: "orbRotation", values: { dir: "N", rotation: "cw" } }]
      : [];
    expect(fight.tick(182500).alerts).toMatchObject(expected);
  },
);

it("advances past the first dash exactly once when its first effect row is missing", () => {
  const fight = run();
  fight.log(100, marker("01D4", other));
  fight.log(181000, marker("0056"));
  fight.log(185000, combatInput.action("817D", boss));
  const packet = { actionSequence: "B000042A", targetCount: 4 };
  expect(
    fight.log(190000, combatInput.action("8180", boss, { ...packet, targetIndex: 2 })).alerts,
  ).toEqual([]);
  expect(
    fight.log(190100, combatInput.action("8180", boss, { ...packet, targetIndex: 3 })).alerts,
  ).toEqual([]);
  expect(fight.tick(190999).alerts).toEqual([]);
  expect(fight.tick(191000).alerts).toMatchObject([{ messageKey: "soakTower" }]);
  expect(fight.log(195000, combatInput.action("8180", boss)).alerts).toEqual([]);
  expect(fight.log(200000, combatInput.action("8180", boss)).alerts).toMatchObject([
    { messageKey: "baitDash" },
  ]);
});

it("keeps Firemeld assignments on their original wave when target rows interleave", () => {
  const fight = run();
  fight.log(100, marker("01D4", other));
  fight.log(230000, marker("0056"));
  fight.log(233500, combatInput.action("817D", boss));
  fight.log(238400, combatInput.action("8180", boss, { actionSequence: "1A" }));
  expect(fight.tick(239400).alerts).toMatchObject([{ messageKey: "soakTower", dueMs: 239400 }]);
  fight.log(244100, combatInput.action("8180", boss, { actionSequence: "1B" }));
  expect(
    fight.log(
      244101,
      combatInput.action("8180", boss, {
        actionSequence: "001a",
        targetIndex: 1,
        targetCount: 8,
      }),
    ).alerts,
  ).toEqual([]);
  expect(fight.log(249700, combatInput.action("8180", boss)).alerts).toMatchObject([
    { messageKey: "baitDash", dueMs: 249700 },
  ]);
});

it("keeps tower recovery on its original wave when a previous Shock target arrives late", () => {
  const fight = run();
  fight.log(100, marker("01D4", other));
  fight.log(230000, marker("0056"));
  fight.log(233500, combatInput.action("817D", boss));
  fight.log(
    239400,
    combatInput.action("8182", boss, {
      actionSequence: "1A",
      targetIndex: 1,
      targetCount: 8,
    }),
  );
  fight.log(245200, combatInput.action("8181", boss));
  expect(
    fight.log(
      246300,
      combatInput.action("8182", boss, {
        actionSequence: "001a",
        targetIndex: 2,
        targetCount: 8,
      }),
    ).alerts,
  ).toEqual([]);
  expect(fight.log(250700, combatInput.action("8181", boss)).alerts).toMatchObject([
    { messageKey: "baitDash", dueMs: 250700 },
  ]);
});

it.each(["8181", "8182"])(
  "uses tower resolution %s to recover a missing Firemeld without shifting the next assignment",
  (shockAbility) => {
    for (const seesFiremeld of [true, false]) {
      const fight = run();
      fight.log(100, marker("01D4", other));
      fight.log(230000, marker("0056"));
      fight.log(233500, combatInput.action("817D", boss));
      const firemeld = seesFiremeld
        ? fight.log(238400, combatInput.action("8180", boss)).alerts
        : [];
      expect(firemeld).toEqual([]);
      expect(fight.tick(239399).alerts).toEqual([]);
      const shock = { actionSequence: "B000052A" };
      const first = shockAbility === "8181" ? shock : { ...shock, targetCount: 8, targetIndex: 1 };
      const towerFrame = fight.log(239400, combatInput.action(shockAbility, boss, first));
      const nextFrame =
        shockAbility === "8181"
          ? fight.tick(239401)
          : fight.log(
              239401,
              combatInput.action(shockAbility, boss, { ...shock, targetCount: 8, targetIndex: 2 }),
            );
      expect([...towerFrame.alerts, ...nextFrame.alerts]).toMatchObject([
        { messageKey: "soakTower", dueMs: 239400 },
      ]);
      expect(fight.log(244100, combatInput.action("8180", boss)).alerts).toEqual([]);
      expect(fight.log(245200, combatInput.action("8181", boss)).alerts).toEqual([]);
      expect(fight.log(249700, combatInput.action("8180", boss)).alerts).toMatchObject([
        { messageKey: "baitDash", dueMs: 249700 },
      ]);
    }
  },
);

it("consumes Dualspell pairing and Roundhouse facing after their respective follow-ups", () => {
  const fight = run();
  fight.log(30000, combatInput.cast("8154", boss));
  expect(fight.log(38000, combatInput.action("8122", boss)).alerts).toMatchObject([
    { messageKey: "outPartners" },
  ]);
  expect(fight.log(68000, combatInput.action("8123", boss)).alerts).toMatchObject([
    { messageKey: "global.getIn" },
  ]);
  fight.log(180000, combatInput.cast("8167", boss));
  expect(fight.log(186000, combatInput.action("8238", boss)).alerts).toMatchObject([
    { messageKey: "inAndBack" },
  ]);
  expect(fight.log(210000, combatInput.action("8239", boss)).alerts).toMatchObject([
    { messageKey: "global.getOut" },
  ]);
});

it("keeps the new Dualspell pairing when an older symbol target row arrives after another symbol", () => {
  const fight = run();
  fight.log(55500, combatInput.cast("8154", boss));
  fight.log(63700, combatInput.action("8122", boss, { actionSequence: "1A" }));
  fight.log(68600, combatInput.cast("8155", boss));
  fight.log(76700, combatInput.action("8123", boss, { actionSequence: "1B" }));
  fight.log(81600, combatInput.cast("8154", boss));
  expect(
    fight.log(
      81601,
      combatInput.action("8122", boss, {
        actionSequence: "001a",
        targetIndex: 1,
        targetCount: 8,
      }),
    ).alerts,
  ).toEqual([]);
  expect(fight.log(89700, combatInput.action("8123", boss)).alerts).toMatchObject([
    { messageKey: "inPartners", dueMs: 89700 },
  ]);
});
