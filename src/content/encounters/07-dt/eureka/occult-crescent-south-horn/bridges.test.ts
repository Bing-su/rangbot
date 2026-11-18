import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-eureka-occult-crescent-south-horn");
if (registration === undefined) {
  throw new Error("Missing South Horn");
}
const southHorn = registration;
const player = { id: "10000001", name: "Player" };
const bhoot = { id: "40000001", name: "Tower Bhoot" };
const seal = (room: string) => "SystemLogMessage 29:00:7DC:00:" + room + ":00";
const position = (id: string, y: number) => `261 105:Change:${id}:PosX:0:PosY:${y}:PosZ:0`;

function enter(job: number, room = "1454") {
  const run = encounterDriver(southHorn, "pronged-passage");
  run.next(combatInput.zone(1, 0, "4E4"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  run.log(100, seal(room));
  return run;
}

it("alarms tanks on the same bridge and tells ranged interrupters which bridge to cover", () => {
  const tank = enter(19);
  tank.log(200, position(player.id, 300));
  tank.log(300, position(bhoot.id, 335));
  expect(tank.log(400, combatInput.cast("A903", bhoot)).alerts).toEqual([]);
  tank.log(500, position(bhoot.id, 300));
  expect(tank.log(600, combatInput.cast("A903", bhoot)).alerts).toMatchObject([
    { messageKey: "interruptBhoot", severity: "alarm", dueMs: 600 },
  ]);
  expect(tank.session.positionRequests).toEqual([]);

  const ranged = enter(23);
  ranged.log(200, position(bhoot.id, 335));
  expect(ranged.log(300, combatInput.cast("A903", bhoot)).alerts).toMatchObject([
    { messageKey: "interruptBhoot.south", severity: "info", dueMs: 300 },
  ]);
  expect(ranged.session.positionRequests).toEqual([]);
});

it("uses one missing-evidence request for the Bhoot and the local tank", () => {
  const run = enter(19);
  const frame = run.log(300, combatInput.cast("A903", bhoot));
  const request = run.request(frame);
  expect(request).toMatchObject({ actorIds: [bhoot.id, player.id], timeoutMs: 750 });
  expect(frame.alerts).toEqual([]);
  const result = run.reply(400, request, {
    kind: "positions",
    positions: [
      { actorId: bhoot.id, x: -10, y: 310, sampledAtMs: 390 },
      { actorId: player.id, x: -10, y: 299, sampledAtMs: 390 },
    ],
  });
  expect(result.alerts).toMatchObject([{ messageKey: "interruptBhoot", severity: "alarm" }]);
});

it("calls Romeo’s Ballad on the sixth distinct idol on the local bridge", () => {
  const run = enter(24);
  run.log(200, position(player.id, 300));
  run.log(210, combatInput.gain("110B", player, player, "602"));
  for (const [index, id] of [
    "40000200",
    "40000201",
    "40000202",
    "40000203",
    "40000204",
    "40000205",
  ].entries()) {
    const at = 300 + index * 30;
    run.log(at, position(id, 301));
    const dense = { id, name: "Tower Idol" };
    run.log(at + 1, combatInput.cast("A61F", dense));
    run.log(at + 2, combatInput.cast("A61F", dense));
  }
  expect(run.alerts).toMatchObject([{ messageKey: "romeosBallad", dueMs: 451 }]);
  expect(run.session.positionRequests).toEqual([]);
});

it("uses the shared stack marker only while Pronged Passage owns the timeline", () => {
  const run = enter(19, "1451");
  const stack = "TargetIcon 1B:10000002:Partner:0000:0000:0064:0000:0000:0000";
  expect(run.log(200, stack).alerts).toEqual([]);
  expect(run.session.positionRequests).toEqual([]);
  run.log(300, seal("1454"));
  run.log(400, position(player.id, 303));
  run.log(500, position("10000002", 337));
  expect(run.log(600, stack).alerts).toEqual([]);
  run.log(700, position("10000002", 304));
  expect(run.log(800, stack).alerts).toMatchObject([
    { messageKey: "global.stackOnPlayer", values: { player: "Partner" } },
  ]);
});

it("uses the 25-second Toxic Minerals timer and filters out a known ineligible phantom job", () => {
  const run = enter(24);
  const guardian = { id: "40000002", name: "Guardian Golem" };
  run.log(200, combatInput.gain("1106", player, player, "102"));
  run.log(300, combatInput.gain("115C", guardian, player, "0", 25));
  expect(run.tick(5800).alerts).toEqual([]);

  run.log(6000, combatInput.gain("1110", player, player, "502"));
  run.log(6100, combatInput.gain("115C", guardian, player, "0", 25));
  expect(run.tick(11599).alerts).toEqual([]);
  expect(run.tick(11600).alerts).toMatchObject([
    { messageKey: "oracleRecuperation", dueMs: 11600 },
  ]);
});
