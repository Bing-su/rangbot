import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-eureka-occult-crescent-south-horn");
if (entry === undefined) {
  throw new Error("Missing South Horn");
}
const southHorn = entry;
const player = { id: "10000001", name: "Player" };
const tablet = { id: "40000001", name: "Demon Tablet" };
const marker = (id: string, target: { id: string; name: string }) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;

function pull(language = "en", options: Record<string, string> = {}) {
  const run = encounterDriver(southHorn, "demon-tablet", language, options);
  run.next(combatInput.zone(1, 0, "4E4"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  run.log(100, "SystemLogMessage 29:00:7DC:00:1450:00");
  return run;
}

function cast(id: string, seconds: number, heading = "0", boss = tablet) {
  return `StartsCasting 14:${boss.id}:${boss.name}:${id}:Action:E0000000::${seconds}:0:0:0:${heading}`;
}

function spawn(id: string, npc: number, x: number, y: number) {
  return `261 105:Add:${id}:BNpcID:${npc.toString(16)}:PosX:${x}:PosY:${y}:PosZ:0`;
}

it.each([
  ["en", "Demon Tablet", "In => Knockback"],
  ["ko", "악마의 석판", "안 => 넉백"],
])(
  "warns in %s on the ray and announces knockback six seconds before impact",
  async (language, name, text) => {
    const run = pull(language);
    const first = run.log(1000, cast("A2F4", 10, "0", { ...tablet, name }));
    expect(first.alerts).toMatchObject([{ messageKey: "tabletMovement.inKnockback", dueMs: 1000 }]);
    const i18n = await content.createI18n(language, southHorn.catalogs);
    expect(content.translate(i18n, "tabletMovement.inKnockback")).toMatchObject({ text });
    expect(run.tick(4999).alerts).toEqual([]);
    expect(run.tick(5000).alerts).toMatchObject([{ messageKey: "global.knockback", dueMs: 5000 }]);
  },
);

it("waits for three unique Chisel marks and clears them at the hit", () => {
  const run = pull();
  const second = { id: "10000002", name: "Second" };
  const third = { id: "10000003", name: "Third" };
  run.log(500, marker("01F1", player));
  run.log(600, marker("01F1", player));
  expect(run.log(700, marker("01F1", second)).alerts).toEqual([]);
  expect(run.log(800, marker("01F1", third)).alerts).toMatchObject([
    { messageKey: "global.tankBusterOnYou", dueMs: 800 },
  ]);
  run.log(900, combatInput.action("A308", tablet));
  run.log(1200, marker("01F1", second));
  run.log(1300, marker("01F1", third));
  expect(run.log(1400, marker("01F1", { id: "10000004", name: "Fourth" })).alerts).toMatchObject([
    { messageKey: "chiselTargets", values: { first: "Second", second: "Third", third: "Fourth" } },
  ]);
});

it.each([
  ["none", "leftThenBehind", "rightBehind"],
  ["optimization", "global.goLeft", "leftAround"],
])("honors the %s strategy after observing the first platform", (strategy, first, second) => {
  const run = pull("en", { "dt-eureka-occult-crescent-south-horn.demonTabletRotation": strategy });
  run.log(900, spawn(player.id, 0, 700, 352));
  expect(run.log(1000, cast("A301", 5, "3.14159")).alerts).toMatchObject([
    { messageKey: first, dueMs: 1000 },
  ]);
  expect(run.log(13200, cast("A302", 5)).alerts).toMatchObject([
    { messageKey: second, dueMs: 13200 },
  ]);
  expect(run.failures).toEqual([]);
});

it("uses the meteor spawn and local status at the 500ms deadline without waiting for a query reply", async () => {
  const run = pull("ko");
  const demon = { ...tablet, name: "악마의 석판" };
  run.log(900, spawn("40000200", 2014582, 700, 349));
  const observed = run.log(1000, cast("A2E4", 10, "0", demon));
  expect(observed.positionRequests).toEqual([]);
  run.log(1100, combatInput.gain("1102", demon, player));
  expect(run.tick(1499).alerts).toEqual([]);
  const [alert] = run.tick(1500).alerts;
  expect(alert).toMatchObject({
    messageKey: "meteorSideMovement",
    dueMs: 1500,
    values: { direction: "N", movement: "out" },
  });
  if (alert?.values === undefined) {
    throw new Error("Missing Cometeor localization values");
  }
  const i18n = await content.createI18n("ko", southHorn.catalogs);
  expect(content.translate(i18n, alert.messageKey, { values: alert.values })).toMatchObject({
    text: "메테오 대상자, 북쪽으로 & 밖으로",
  });
});

it("uses a fresh discovery reply, or warns at the same deadline with incomplete evidence", () => {
  const run = pull();
  const observed = run.log(1000, cast("A2E4", 10));
  const request = run.request(observed);
  expect(request).toMatchObject({ bnpcId: 2014582, timeoutMs: 500 });
  run.reply(1250, request, {
    kind: "positions",
    positions: [{ actorId: "40000200", bnpcId: 2014582, x: 700, y: 409, sampledAtMs: 1200 }],
  });
  expect(run.tick(1500).alerts).toMatchObject([
    { messageKey: "tabletSideMovement", values: { direction: "N", movement: "out" } },
  ]);
  run.log(12000, cast("A2E4", 10));
  expect(run.tick(12500).alerts).toMatchObject([
    { messageKey: "tabletMovement.out", dueMs: 12500 },
  ]);
});

it.each([
  { marked: true, message: "cometLaunch.S.out", dueMs: 1140, durationMs: 16700 },
  { marked: false, message: "launchTowardsBoss", dueMs: 10840, durationMs: 7000 },
])(
  "gives $message at the original audience-relative time",
  ({ marked, message, dueMs, durationMs }) => {
    const run = pull();
    run.log(1000, cast("A2E4", 10));
    const north = marked ? player : { id: "10000005", name: "Other" };
    run.log(1100, marker("023E", north));
    run.log(1110, marker("023E", north));
    run.log(1120, marker("023F", { id: "10000002", name: "Second" }));
    run.log(1130, marker("023F", { id: "10000003", name: "Third" }));
    run.log(1140, marker("023E", { id: "10000004", name: "Fourth" }));
    if (!marked) {
      run.tick(dueMs - 1);
      run.tick(dueMs);
    }
    expect(run.alerts.filter(({ messageKey }) => messageKey === message)).toMatchObject([
      { dueMs, durationMs },
    ]);
    expect(run.alerts.some(({ messageKey }) => messageKey === "tabletMovement.out")).toBe(!marked);
  },
);

it("accepts four statues with consistent known slots and refreshes the corner from cast-extra evidence", () => {
  const run = pull();
  run.log(900, spawn("40000201", 2014581, 688, 352));
  run.log(910, spawn("40000202", 2014581, 712, 362.5));
  run.log(920, spawn("40000203", 2014581, 688, 395.5));
  run.log(930, spawn("40000204", 2014581, 712, 404));
  run.log(1000, cast("A2E9", 5));
  expect(run.tick(1500).alerts).toMatchObject([
    { messageKey: "frontRightLater", durationMs: 21000 },
  ]);
  run.log(1900, "263 107:40000001:A2F1:688:352:0:0");
  expect(run.log(2000, cast("AA01", 10)).alerts).toMatchObject([
    { messageKey: "towersIn", values: { direction: "N" } },
  ]);
  run.tick(12000);
  run.log(12100, "263 107:40000201:A2EB:688:388:0:0");
  expect(run.log(13000, combatInput.action("A2EF", tablet)).alerts).toMatchObject([
    { messageKey: "tabletCorner.backLeft" },
  ]);
});
