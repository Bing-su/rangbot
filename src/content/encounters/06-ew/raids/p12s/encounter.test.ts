import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { definitions } from "$src/resources/protocol/log-lines";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const athena = { id: "40000001", name: "Athena" };
const pallas = { id: "40000002", name: "Pallas Athena" };
const anthropos = { id: "40000003", name: "Anthropos" };
const clone = { id: "40000004", name: "Hemitheos" };
const player = { id: "10000001", name: "Player" };
const buddy = { id: "10000002", name: "Buddy" };
const registered = encounter(loadEncounterAssets("./encounters/06-ew/raids/p12s"));

function setup(options: Record<string, string> = {}) {
  const run = encounterDriver(registered, "p12s", "en", options);
  run.next({ kind: "zoneSnapshot", zoneId: "482", elapsedMs: 0 });
  run.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  return run;
}

function mark(id: string, target = player) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function castAt(ability: string, actor: typeof athena, x: number, y: number) {
  return `StartsCasting 14:${actor.id}:${actor.name}:${ability}:Action:E0000000::1.5:${x}:${y}:0:0`;
}

function add(id: string, npcBaseId: string, npcNameId: string, x: number, y: number) {
  return `AddCombatant 03:${id}:Actor:00:5A:0000:00::${npcNameId}:${npcBaseId}:100:100:0:0:0:0:${x}:${y}:0:0`;
}

function tether(id: string, from: typeof athena, to: typeof player) {
  return `Tether 23:${from.id}:${from.name}:${to.id}:${to.name}:0000:0000:${id}:0000:0000:0000`;
}

it("uses the anchored wing sides and the first surviving row of each wing hit", () => {
  const run = setup();
  expect(run.log(100, combatInput.cast("82E8", athena)).alerts).toMatchObject([
    { messageKey: "wingSide.right" },
  ]);
  run.log(150, mark("01A9", athena));
  run.log(200, mark("01A7", athena));
  expect(run.log(250, mark("01B2", athena)).alerts).toMatchObject([
    { messageKey: "wingAll", values: { first: "right", second: "swap", third: "stay" } },
  ]);
  const secondRow = { actionSequence: "800000FF", target: buddy, targetIndex: 1, targetCount: 2 };
  expect(run.log(7200, combatInput.action("82E8", athena, secondRow)).alerts).toMatchObject([
    { messageKey: "wingMove.swap" },
  ]);
  expect(
    run.log(7201, combatInput.action("82E8", athena, { actionSequence: secondRow.actionSequence }))
      .alerts,
  ).toEqual([]);
  expect(run.log(10200, combatInput.action("82EA", athena)).alerts).toMatchObject([
    { messageKey: "wingMove.stay" },
  ]);
  expect(run.failures).toEqual([]);
});

it.each([
  { name: "complete, first tank hit", first: player, swap: false },
  { name: "complete, first tank missed", first: { id: "10000003", name: "Other" }, swap: true },
  { name: "first target row missing", first: undefined, swap: false },
])("resolves the second Glaukopis hit ($name)", ({ first, swap }) => {
  const run = setup();
  run.next({ kind: "playerSnapshot", playerId: player.id, job: jobIds.PLD, elapsedMs: 2 });
  expect(run.log(94000, combatInput.cast("82FC", athena, player)).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou" },
  ]);
  const action = { actionSequence: "B000062A", targetCount: 2 };
  if (first !== undefined) {
    run.log(
      100000,
      combatInput.action("82FD", athena, { ...action, targetIndex: 0, target: first }),
    );
  }
  for (const elapsedMs of [100000, 100001]) {
    run.log(
      elapsedMs,
      combatInput.action("82FD", athena, { ...action, targetIndex: 1, target: buddy }),
    );
  }
  expect(run.tick(100099).alerts).toEqual([]);
  expect(run.tick(100100).alerts).toMatchObject(swap ? [{ messageKey: "global.tankSwap" }] : []);
  expect(run.failures).toEqual([]);
});

it("proves a swap from a complete single-target Glaukopis hit", () => {
  const run = setup();
  run.next({ kind: "playerSnapshot", playerId: player.id, job: jobIds.PLD, elapsedMs: 2 });
  run.log(94000, combatInput.cast("82FC", athena, player));
  run.log(100000, combatInput.action("82FD", athena, { target: buddy }));
  expect(run.tick(100100).alerts).toMatchObject([{ messageKey: "global.tankSwap" }]);
});

it("follows the first and second Gaiaochos geometry and consumes each Ultima Blow group", () => {
  const run = setup();
  run.log(100, combatInput.cast("8326", pallas));
  expect(run.log(150, combatInput.cast("832F", pallas)).alerts).toMatchObject([
    { messageKey: "stackForTethers", severity: "info" },
  ]);
  run.log(200, castAt("8330", clone, 100, 80));
  run.log(300, castAt("8330", { ...clone, id: "40000005" }, 110, 80));
  expect(run.log(400, castAt("8330", { ...clone, id: "40000006" }, 110, 90)).alerts).toMatchObject([
    { messageKey: "raySafe", values: { first: "NW", second: "SE" } },
  ]);
  expect(run.log(500, combatInput.cast("8329", pallas)).alerts).toMatchObject([
    { messageKey: "vertical" },
  ]);
  run.log(800, combatInput.cast("8326", pallas));
  expect(run.log(900, combatInput.cast("832B", pallas)).alerts).toEqual([]);
  expect(run.log(1000, tether("0009", buddy, player)).alerts).toMatchObject([
    {
      messageKey: "breakTetherGeocentrism",
      values: { geocentrism: "horizontal", partner: "Buddy" },
    },
  ]);
  run.log(2000, tether("0001", clone, buddy));
  run.log(2100, tether("0001", anthropos, player));
  expect(run.tick(2500).alerts).toMatchObject([{ messageKey: "stretchTether", severity: "info" }]);
  run.log(8000, tether("0001", clone, buddy));
  expect(run.tick(8500).alerts).toMatchObject([{ messageKey: "blockTether" }]);
  expect(run.failures).toEqual([]);
});

it("resolves one Superchain opening from the three expected spawn types", () => {
  const run = setup();
  run.log(100, combatInput.cast("82DA", athena));
  run.log(200, add("40000010", "16178", "12377", 100, 98));
  run.log(201, add("40000011", "16179", "12377", 102, 98));
  expect(run.log(202, add("40000012", "16176", "12377", 110, 90)).alerts).toMatchObject([
    { messageKey: "chainOneFirst", values: { direction: "NE", proximity: "in", party: "protean" } },
  ]);
  expect(run.failures).toEqual([]);
});

it.each([
  { noFlip: false, key: "classicalFirst", durationMs: 12000, row: "northRow", lean: "S" },
  { noFlip: true, key: "classicalFinal", durationMs: 7000, row: "middleRow", lean: "N" },
])(
  "uses the Classical assignment after 8.5 seconds (no flip: $noFlip)",
  ({ noFlip, key, durationMs, row, lean }) => {
    const run = setup({
      "ew-raid-p12s.classicalConceptsPairOrder": "xsct",
      "ew-raid-p12s.classicalConcepts2ActualNoFlip": String(noFlip),
    });
    run.log(100, combatInput.cast("8682", pallas));
    run.log(150, mark("01D4", buddy));
    if (noFlip) {
      run.log(180, combatInput.cast("8331", pallas));
    }
    run.log(200, combatInput.cast("8331", pallas));
    run.log(6500, mark("0172"));
    run.log(6510, combatInput.gain("DE8", pallas, player));
    const board = [
      ["16184", "16183", "16184", "16185"],
      ["16183", "16185", "16183", "16184"],
      ["16185", "16184", "16185", "16183"],
    ];
    for (const [rowIndex, colors] of board.entries()) {
      for (const [column, color] of colors.entries()) {
        const index = rowIndex * 4 + column;
        const id = (0x40001000 + index).toString(16);
        run.log(6600 + index, add(id, color, "12388", 88 + column * 8, 84 + rowIndex * 8));
      }
    }
    expect(run.tick(8699).alerts).toEqual([]);
    expect(run.tick(8700).alerts).toMatchObject([
      { messageKey: key, durationMs, values: { column: "outsideWest", row, lean } },
    ]);
    expect(run.failures).toEqual([]);
  },
);

it("reports only distinct Caloric transfers and retains Pangenesis' opening color assignment", () => {
  const run = setup();
  run.log(100, combatInput.cast("8338", pallas));
  run.log(2000, combatInput.cast("833F", pallas));
  run.log(2100, combatInput.gain("E09", pallas, player, "01", 20));
  run.log(2110, combatInput.gain("E22", pallas, player, "00", 20));
  run.log(2120, combatInput.gain("DF8", pallas, player, "00", 20));
  expect(run.tick(2610).alerts).toMatchObject([{ messageKey: "longLight" }]);
  run.log(5000, combatInput.cast("8338", pallas));
  expect(run.log(5200, combatInput.gain("E08", pallas, player)).alerts).toMatchObject([
    { messageKey: "passFire" },
  ]);
  expect(run.log(5210, combatInput.gain("E08", pallas, player)).alerts).toEqual([]);
  expect(run.log(6200, combatInput.gain("E08", pallas, buddy)).alerts).toMatchObject([
    { messageKey: "moveAway" },
  ]);
  expect(run.failures).toEqual([]);
});

it("selects the first pair of Engravement tower positions after the clone query", () => {
  const run = setup({ "ew-raid-p12s.engravement1DropTower": "quadrant" });
  const adds = [
    { ...anthropos, id: "40000010" },
    { ...anthropos, id: "40000011" },
    { ...anthropos, id: "40000012" },
    { ...anthropos, id: "40000013" },
  ];
  for (const [index, actor] of adds.entries()) {
    run.log(100 + index, tether(index < 2 ? "00EA" : "00E9", actor, buddy));
  }
  const actionSequence = "000000A1";
  run.log(
    200,
    combatInput.action("8305", athena, { actionSequence, targetIndex: 1, targetCount: 2 }),
  );
  run.log(201, combatInput.action("8305", athena, { actionSequence }));
  const frame = run.log(500, combatInput.gain("DFB", athena, player));
  const request = run.request(frame);
  expect(request).toMatchObject({ actorIds: adds.map((actor) => actor.id) });
  const positions = [
    { actorId: "40000010", x: 97, y: 75, sampledAtMs: 500 },
    { actorId: "40000011", x: 125, y: 97, sampledAtMs: 500 },
    { actorId: "40000012", x: 103, y: 125, sampledAtMs: 500 },
    { actorId: "40000013", x: 75, y: 103, sampledAtMs: 500 },
  ];
  expect(run.reply(501, request, { kind: "positions", positions }).alerts).toMatchObject([
    { messageKey: "dropTowerTwoSpots", values: { color: "light", first: "SW", second: "NW" } },
  ]);
  expect(run.failures).toEqual([]);
});

it("announces each Palladion White Flame group once across interleaved observations", () => {
  const run = setup();
  run.log(283000, combatInput.cast("82F5", athena));
  run.tick(285000);
  expect(
    run.log(291000, combatInput.action("82EF", anthropos, { actionSequence: "1A" })).alerts,
  ).toMatchObject([{ messageKey: "whiteFlameGroup", values: { first: 6, second: 8 } }]);
  expect(
    run.log(297000, combatInput.action("82EF", anthropos, { actionSequence: "1B" })).alerts,
  ).toMatchObject([{ messageKey: "whiteFlameGroup", values: { first: 1, second: 3 } }]);
  expect(
    run.log(297001, combatInput.action("82EF", anthropos, { actionSequence: "001a" })).alerts,
  ).toEqual([]);
  expect(run.log(303000, combatInput.action("82EF", anthropos)).alerts).toMatchObject([
    { messageKey: "whiteFlameGroup", values: { first: 2, second: 4 } },
  ]);
});

it.each([
  { targetX: "110", key: "engravementDropSide", values: { color: "light", spot: "corner" } },
  { targetX: "", key: "dropTowerColor", values: { color: "light" } },
])("uses the player's Shock coordinate for Engravement ($targetX)", ({ targetX, key, values }) => {
  const run = setup();
  run.log(100, combatInput.action("8305", athena, { actionSequence: "1A" }));
  run.log(200, combatInput.action("8305", athena));
  run.log(201, combatInput.action("8305", athena, { actionSequence: "001a" }));
  run.log(300, combatInput.action("8305", athena));
  run.log(400, combatInput.gain("DFB", athena, player));
  run.log(450, castAt("82F1", anthropos, 75, 97));
  const ability = definitions.find(({ type }) => type === "21");
  if (ability === undefined || !("targetX" in ability.fields)) {
    throw new Error("Missing Ability protocol fields");
  }
  const fields = combatInput.action("8312", athena, { target: player }).split("|");
  fields[ability.fields.x] = "100";
  fields[ability.fields.targetX] = targetX;
  expect(run.log(500, fields.join("|")).alerts).toMatchObject([{ messageKey: key, values }]);
  expect(run.failures).toEqual([]);
});
