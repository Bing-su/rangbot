import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });
const registration = encounter(loadEncounterAssets("./encounters/06-ew/raids/p7s"));
const boss = { id: "40000001", name: "Agdistis" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function enter() {
  const run = encounterDriver(registration, "p7s");
  run.next({ kind: "zoneSnapshot", zoneId: "43E", elapsedMs: 0 });
  run.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  return run;
}

function marker(id: string) {
  return `TargetIcon 1B:${other.id}:${other.name}:0000:0000:${id}:0000:0000:0000`;
}

function minotaurTether(targetId: string, tetherId = "0039") {
  return `Tether 23:40000020:Immature Minotaur:${targetId}:Target:0000:0000:${tetherId}:0:0:0`;
}

it("uses the two ID-ordered birds at the Forbidden Fruit deadline", () => {
  const run = enter();
  for (let index = 0; index < 13; index += 1) {
    const id = (0x40000010 + index).toString(16).toUpperCase();
    run.log(
      63000 + index,
      `AddCombatant 03:${id}:Forbidden Fruit:00:90:0000:0::0:1:100:100:0:0:0:0:0:0:0:0`,
    );
  }
  const row = { actionSequence: "70000001" };
  run.log(64500, combatInput.action("7811", boss, row));
  run.log(64501, combatInput.action("7811", boss, { ...row, targetIndex: 1, targetCount: 2 }));
  expect(run.tick(64999).positionRequests).toEqual([]);
  const request = run.request(run.tick(65000));
  expect(request).toMatchObject({ actorIds: ["40000018", "40000019"] });
  const frame = run.reply(65020, request, {
    kind: "positions",
    positions: [
      { actorId: "40000018", x: 88, y: 82, sampledAtMs: 65010 },
      { actorId: "40000019", x: 110, y: 91, sampledAtMs: 65010 },
    ],
  });
  expect(frame.alerts).toMatchObject([{ messageKey: "platform", values: { side: "left" } }]);
});

it("preserves the Purgation order and marks an absent effect as unknown", () => {
  const run = enter();
  run.log(79000, marker("013E"));
  run.log(397000, combatInput.gain("CEE", boss, player, "00", 10));
  run.log(397010, combatInput.gain("D42", boss, player, "00", 25));
  run.log(397020, combatInput.gain("D44", boss, player, "00", 55));
  expect(run.tick(397499).alerts).toEqual([]);
  expect(run.tick(397500).alerts).toMatchObject([
    {
      messageKey: "purgationOrder",
      durationMs: 55000,
      values: { first: "spread", second: "stack", third: "unknown", fourth: "stack" },
    },
  ]);
  expect(run.log(401500, marker("00A6")).alerts).toMatchObject([
    { messageKey: "purgation.spread" },
  ]);
  expect(run.log(416500, marker("00A6")).alerts).toMatchObject([{ messageKey: "purgation.stack" }]);
  expect(run.log(431500, marker("00A6")).alerts).toEqual([]);
  expect(run.log(446500, marker("00A6")).alerts).toMatchObject([{ messageKey: "purgation.stack" }]);
});

it.each([
  { firstMarker: true, firstRow: true },
  { firstMarker: false, firstRow: true },
  { firstMarker: false, firstRow: false },
])(
  "keeps the second Purgation marker in slot two, firstMarker=$firstMarker firstRow=$firstRow",
  ({ firstMarker, firstRow }) => {
    const run = enter();
    run.log(79000, marker("013E"));
    run.log(397000, combatInput.gain("CEE", boss, player, "00", 10));
    run.log(397001, combatInput.gain("D42", boss, player, "00", 25));
    run.log(397002, combatInput.gain("D40", boss, player, "00", 40));
    run.log(397003, combatInput.gain("D44", boss, player, "00", 55));
    run.tick(397500);
    if (firstMarker) {
      run.log(401500, marker("00A6"));
    }
    const actionSequence = "70000001";
    if (firstRow) {
      run.log(407500, combatInput.action("781C", boss, { actionSequence }));
    }
    run.log(407500, combatInput.action("781B", boss));
    run.log(
      407501,
      combatInput.action("781C", boss, { actionSequence, targetIndex: 1, targetCount: 3 }),
    );
    run.log(
      407502,
      combatInput.action("781C", boss, { actionSequence, targetIndex: 2, targetCount: 3 }),
    );
    expect(run.log(416500, marker("00A6")).alerts).toMatchObject([
      { messageKey: "purgation.stack" },
    ]);
    run.log(422500, combatInput.action("781C", boss));
    expect(run.log(431500, marker("00A6")).alerts).toMatchObject([
      { messageKey: "purgation.spread" },
    ]);
  },
);

it("uses Aero III for a Purgation round without its reminder or Holy III", () => {
  const run = enter();
  run.log(79000, marker("013E"));
  run.log(397000, combatInput.gain("CEE", boss, player, "00", 10));
  run.log(397001, combatInput.gain("D42", boss, player, "00", 25));
  run.log(397002, combatInput.gain("D40", boss, player, "00", 40));
  run.log(397003, combatInput.gain("D44", boss, player, "00", 55));
  run.log(407500, combatInput.action("781B", boss, { targetIndex: 1, targetCount: 4 }));
  expect(run.log(416500, marker("00A6")).alerts).toMatchObject([{ messageKey: "purgation.stack" }]);
  run.log(422500, combatInput.action("781C", boss));
  run.log(422501, combatInput.action("781B", boss));
  expect(run.log(431500, marker("00A6")).alerts).toMatchObject([
    { messageKey: "purgation.spread" },
  ]);
});

it.each([
  { finalOffset: 3, warningOffset: 100 },
  { finalOffset: 150, warningOffset: 200 },
])("warns a complete Famine group at +$warningOffset ms", ({ finalOffset, warningOffset }) => {
  const run = enter();
  run.log(500000, combatInput.cast("7A4F", boss));
  for (const [index, target] of ["10000003", "10000004", "10000005"].entries()) {
    run.log(501000 + index, minotaurTether(target));
  }
  expect(run.log(501000 + finalOffset, minotaurTether("10000006")).alerts).toEqual([]);
  expect(run.tick(501000 + warningOffset - 1).alerts).toEqual([]);
  expect(run.tick(501000 + warningOffset).alerts).toMatchObject([
    { messageKey: "famineNoTether", severity: "alert", dueMs: 501000 + warningOffset },
  ]);
  expect(run.tick(501300).alerts).toEqual([]);
});

it("leaves an incomplete Famine group silent and starts the next group fresh", () => {
  const run = enter();
  run.log(500000, combatInput.cast("7A4F", boss));
  run.log(501000, minotaurTether(other.id));
  run.log(501010, minotaurTether(other.id, "0001"));
  expect(run.tick(501200).alerts).toEqual([]);

  run.log(511000, combatInput.cast("7A4F", boss));
  for (const [index, target] of ["10000003", "10000004", "10000005"].entries()) {
    run.log(512000 + index, minotaurTether(target));
  }
  expect(run.tick(512200).alerts).toEqual([]);
});

it("uses the first matching tether's +100 ms deadline for an untethered fourth Fruit", () => {
  const run = enter();
  for (const at of [64500, 119200, 162700, 205300]) {
    run.log(at, combatInput.action("7811", boss));
  }
  const tethers = ["0001", "0006", "0006", "0006", "0006", "0039"];
  for (const [index, tether] of tethers.entries()) {
    run.log(210000 + index, minotaurTether(`1000000${index + 2}`, tether));
  }
  run.log(210010, minotaurTether("10000002"));
  expect(run.tick(210099).alerts).toEqual([]);
  expect(run.tick(210100).alerts).toMatchObject([
    { messageKey: "noTether", severity: "info", dueMs: 210100 },
  ]);
  expect(run.tick(210300).alerts).toEqual([]);
});

it("keeps the Fruit 4 fallback on the first collection-closing tether's deadline", () => {
  const run = enter();
  for (const at of [64500, 119200, 162700, 205300]) {
    run.log(at, combatInput.action("7811", boss));
  }
  const tethers = [
    [0, "0001"],
    [90, "0006"],
    [130, "0006"],
    [140, "0006"],
    [150, "0006"],
    [160, "0039"],
  ] as const;
  for (const [index, [offset, tether]] of tethers.entries()) {
    run.log(210000 + offset, minotaurTether(`1000000${index + 2}`, tether));
  }
  expect(run.tick(210230).alerts).toEqual([]);
  expect(run.tick(210289).alerts).toEqual([]);
  expect(run.tick(210290).alerts).toMatchObject([{ messageKey: "noTether", dueMs: 210290 }]);
  expect(run.tick(210500).alerts).toEqual([]);
});

it.each([50, 120])(
  "warns 100 ms after a Famine tether on you arriving %i ms into collection",
  (offset) => {
    const run = enter();
    run.log(500000, combatInput.cast("7A4F", boss));
    run.log(501000, minotaurTether(other.id));
    run.log(501000 + offset, minotaurTether(player.id));
    run.log(501001 + offset, minotaurTether(player.id, "0001"));
    expect(run.tick(501099 + offset).alerts).toEqual([]);
    expect(run.tick(501100 + offset).alerts).toMatchObject([
      { messageKey: "famineMinotaurTether", severity: "info" },
    ]);
    run.log(501180 + offset, minotaurTether(player.id));
    expect(run.tick(501400).alerts).toEqual([]);
  },
);
