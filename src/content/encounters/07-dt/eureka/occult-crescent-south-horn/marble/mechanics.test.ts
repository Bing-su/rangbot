import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-eureka-occult-crescent-south-horn");
if (registration === undefined) {
  throw new Error("Missing South Horn");
}
const southHorn = registration;
const dragon = { id: "40000001", name: "Marble Dragon" };
const local = { id: "10000009", name: "Player" };
const cross = (id: string, x: number, y: number) =>
  `261 105:Add:${id}:BNpcID:${(2014547).toString(16)}:PosX:${x}:PosY:${y}:PosZ:0`;
const mark = (marker: string, id: string) =>
  `TargetIcon 1B:${id}:Player:0000:0000:${marker}:0000:0000:0000`;

function enter(strategy = "cross", withSeal = true) {
  const run = encounterDriver(southHorn, "marble-mechanics", "en", {
    "dt-eureka-occult-crescent-south-horn.imitationRainStrategy": strategy,
  });
  run.next(combatInput.zone(1, 0, "4E4"));
  run.next({
    kind: "playerSnapshot",
    playerId: local.id,
    playerName: local.name,
    elapsedMs: 0,
    job: 19,
  });
  if (withSeal) {
    run.log(100, "SystemLogMessage 29:00:7DC:00:1452:00");
  }
  return run;
}

it("announces raw cross positions at 500 ms and chooses the 6.3-second directional bait cue", () => {
  const run = enter();
  run.log(1000, combatInput.action("7687", dragon));
  run.log(1030, cross("40000300", -343, 141));
  run.log(1050, cross("40000301", -331, 173));
  expect(run.log(1100, combatInput.action("7797", dragon)).positionRequests).toEqual([]);
  expect(run.tick(1599).alerts).toEqual([]);
  expect(run.tick(1600).alerts).toMatchObject([
    { messageKey: "marbleRainLater", dueMs: 1600, values: { side: "E" } },
  ]);
  expect(run.tick(19099).alerts).toEqual([]);
  expect(run.tick(19100).alerts).toMatchObject([{ messageKey: "marbleBaitThen.E", dueMs: 19100 }]);
  expect(run.log(21800, combatInput.cast("77C1", dragon)).alerts).toMatchObject([
    { messageKey: "marbleSide.E", dueMs: 21800 },
  ]);
});

it("uses a wall icicle instead of a cross query for the ice strategy", () => {
  const run = enter("ice");
  run.log(1000, combatInput.action("7687", dragon));
  expect(run.log(1100, combatInput.action("7797", dragon)).positionRequests).toEqual([]);
  run.log(1200, "263 107:40000200:75E4:-354:153:0:0");
  expect(run.log(1400, combatInput.cast("77C1", dragon)).alerts).toMatchObject([
    { messageKey: "marbleSide.W", dueMs: 1400 },
  ]);
});

it("queries Icewind after the original 5.7 seconds and combines the direction with the cross pattern", async () => {
  const run = enter();
  run.log(200, combatInput.action("7687", dragon));
  run.log(1300, combatInput.action("7687", dragon));
  run.log(1320, cross("40000300", -321, 141));
  run.log(1340, cross("40000301", -353, 173));
  run.log(1360, cross("40000302", -337, 157));
  run.log(1400, combatInput.action("7797", dragon));
  expect(run.tick(1900).alerts).toMatchObject([{ messageKey: "marbleSide.W" }]);
  const actor = "40000400";
  run.log(
    2000,
    `AddCombatant 03:${actor}:Icewind:00:100:0000:00::0:0:30460:30460:10000:10000:0:0:-362:157:0:1.95`,
  );
  expect(run.tick(7699).positionRequests).toEqual([]);
  const request = run.request(run.tick(7700));
  expect(request).toMatchObject({ actorIds: [actor], required: ["heading"] });
  const [alert] = run.reply(7760, request, {
    kind: "positions",
    positions: [{ actorId: actor, sampledAtMs: 7750, x: -362, y: 157, heading: Math.PI }],
  }).alerts;
  expect(alert).toMatchObject({
    messageKey: "twisterRain2WithOrder",
    values: { order: "circles", turn: "clockwise" },
  });
  if (alert === undefined) {
    throw new Error("Missing Icewind direction");
  }
  const i18n = await content.createI18n("ko", southHorn.catalogs);
  expect(content.translate(i18n, alert.messageKey, { values: alert.values ?? {} })).toMatchObject({
    text: "원 먼저 + 시계방향",
  });
});

it("uses the dive direction for both tower sets and clears it after impact", () => {
  const run = enter();
  const startsDive = combatInput.action("7795", dragon).split("|");
  startsDive[40] = "-337";
  startsDive[41] = "157";
  const request = run.request(run.log(200, startsDive.join("|")));
  expect(
    run.reply(300, request, {
      kind: "positions",
      positions: [{ actorId: dragon.id, sampledAtMs: 250, x: -337, y: 135 }],
    }).alerts,
  ).toMatchObject([
    { messageKey: "marbleDiveAxisThenTowers", values: { first: "N", second: "S" } },
  ]);
  run.log(400, combatInput.cast("93BB", dragon));
  expect(run.tick(1900).alerts).toMatchObject([
    { messageKey: "marbleAxisThenTowers", values: { towers: "intercardinal" } },
  ]);
  run.log(2000, combatInput.cast("7614", dragon).replace(":1.50:", ":0.70:"));
  run.log(2480, combatInput.action("7615", dragon));
  expect(run.tick(2700).alerts).toMatchObject([{ messageKey: "marbleTowerGroup.intercardinal" }]);
  expect(run.log(3500, "263 107:40000400:A716:-331:148:0:0").alerts).toMatchObject([
    { messageKey: "marbleTowerLayout.vertical" },
  ]);
});

it("recovers the rain number at the unique add transition or Wicked Water", () => {
  const run = enter("cross", false);
  run.log(1000, combatInput.action("7687", dragon));
  expect(run.session.sharedState?.marble).toMatchObject({ rain: null });
  run.log(3000, combatInput.action("76D3", dragon));
  run.log(5000, combatInput.action("7687", dragon));
  expect(run.session.sharedState?.marble).toMatchObject({ rain: 3 });
  run.log(10000, combatInput.cast("77E7", dragon));
  run.log(12000, combatInput.action("7687", dragon));
  expect(run.session.sharedState?.marble).toMatchObject({ rain: 5 });
});

it("recovers the Wicked Water schedule when its cast packet was missed", () => {
  const run = enter("cross", false);
  run.log(1000, combatInput.action("77E7", dragon));
  expect(run.session.structured?.frame.phaseId).toBe("marble-dragon/adds");
  expect(run.upcoming().find(({ id }) => id.endsWith("/imitation-rain-507258"))?.remainingMs).toBe(
    2100,
  );
  run.log(3100, combatInput.action("7687", dragon));
  expect(run.session.sharedState?.marble).toMatchObject({ rain: 5 });
});

it("recognizes the sixth distinct Dread Deluge target", () => {
  const run = enter();
  expect(run.log(200, mark("00DA", local.id)).alerts).toEqual([]);
  run.log(6000, combatInput.cast("77F1", dragon));
  for (const [index, id] of [
    "10000001",
    "10000002",
    "10000003",
    "10000004",
    "10000005",
  ].entries()) {
    expect(run.log(6200 + index, mark("00DA", id)).alerts).toEqual([]);
  }
  expect(run.log(6210, mark("00DA", local.id)).alerts).toMatchObject([
    { messageKey: "marbleDelugeSelf" },
  ]);
});

it("keeps the 20-second Wicked Water reminder for the marked player", () => {
  const run = enter("cross", false);
  run.log(1000, combatInput.cast("77E7", dragon));
  expect(run.log(1100, mark("0017", local.id)).alerts).toMatchObject([
    { messageKey: "marbleWickedWater", durationMs: 20000 },
  ]);
  expect(run.tick(21099).alerts).toEqual([]);
  expect(run.tick(21100).alerts).toMatchObject([{ messageKey: "marbleTakeIceHit", dueMs: 21100 }]);
});

it("uses Rain 6's rotation through Rain 7 and reverses the axis after towers", () => {
  const run = enter("cross", false);
  run.log(200, combatInput.cast("77E7", dragon));
  run.log(300, combatInput.action("7687", dragon));
  run.log(1400, combatInput.action("7687", dragon));
  run.log(1420, cross("40000300", -337, 135));
  run.log(1430, cross("40000301", -337, 179));
  run.log(1450, combatInput.action("7797", dragon));
  const actor = "40000400";
  run.log(
    2000,
    `AddCombatant 03:${actor}:Icewind:00:100:0000:00::0:0:30460:30460:10000:10000:0:0:-354.5:174.5:0:1.95`,
  );
  const request = run.request(run.tick(7700));
  expect(
    run.reply(7750, request, {
      kind: "positions",
      positions: [
        { actorId: actor, sampledAtMs: 7730, x: -354.5, y: 174.5, heading: (-3 * Math.PI) / 4 },
      ],
    }).alerts,
  ).toMatchObject([
    {
      messageKey: "twisterRain6WithOrder",
      values: { order: "circles", turn: "clockwise", axis: "northSouth" },
    },
  ]);
  expect(run.log(8000, combatInput.cast("77C1", dragon)).alerts).toMatchObject([
    { messageKey: "marbleSide.northSouth" },
  ]);
  expect(run.log(8100, "263 107:40000400:A716:-331:148:0:0").alerts).toMatchObject([
    { messageKey: "marbleTowersThenAxis", values: { arrangement: "vertical", axis: "eastWest" } },
  ]);
  run.log(8400, combatInput.cast("7615", dragon));
  expect(run.tick(9900).alerts).toMatchObject([{ messageKey: "marbleAxis.eastWest" }]);

  run.log(10500, combatInput.action("7687", dragon));
  run.log(10520, cross("40000310", -359, 157));
  run.log(10530, cross("40000311", -315, 157));
  run.log(10600, combatInput.action("7797", dragon));
  expect(run.tick(11100).alerts).toMatchObject([{ messageKey: "twisterOrder.crosses" }]);
});
