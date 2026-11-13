import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-alliance-windurst-third-walk");
if (entry === undefined) {
  throw new Error("Missing Windurst");
}
const registration = entry;

function driver() {
  const run = encounterDriver(registration, "windurst");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "558" });
  return run;
}

it.each([
  ["1594", "shantotto", "C40B", "Shantotto the Demon", 159200],
  ["1597", "alexander", "C3E9", "Alexander Resurrected", 200300],
  ["1591", "promathia", "C4AB", "Promathia", 312400],
  ["1592", "king", "BFF3", "Hollow King", 211200],
] as const)(
  "starts on seal %s and recovers independently at %s",
  (seal, phase, ability, name, offset) => {
    const normal = driver();
    const started = normal.log(1000, `SystemLogMessage 29:80000001:7DC:0:${seal}:F`);
    expect(started.structured?.frame.phaseId).toBe(`${phase}/arena`);
    const late = driver();
    const recovered = late.log(1000, combatInput.action(ability, { id: "40000001", name }));
    expect(recovered.structured?.frame.phaseId).toBe(`${phase}/arena`);
    expect(
      recovered.structured?.frame.clocks.some(({ originMs }) => originMs === 1000 - offset),
    ).toBe(true);
    expect(recovered.structured?.frame.timelineError).toBeUndefined();
  },
);

it("delivers the delayed Divine Arrow reminder in both languages", async () => {
  const run = driver();
  run.log(100, "TargetIcon 1B:10000001:Player:0000:0000:02B3:0000:0000:0000");
  expect(run.tick(6099).alerts).toEqual([]);
  const [alert] = run.tick(6100).alerts;
  expect(alert).toMatchObject({ messageKey: "arrowClockwise", dueMs: 6100 });
  if (alert === undefined || alert.speechKey === undefined) {
    throw new Error("Missing Divine Arrow reminder");
  }
  const i18n = await content.createI18n("en", registration.catalogs);
  for (const [language, expected] of [
    ["en", "Get Behind => Clockwise"],
    ["ko", "뒤로 이동 => 시계방향"],
  ] as const) {
    expect(content.translate(i18n, alert.messageKey, { language }).text).toBe(expected);
    expect(content.translate(i18n, alert.speechKey, { language }).text).toBe(expected);
  }
});

const platformPlayer = { id: "10000001", name: "Player" };
const promathia = { id: "40000001", name: "Promathia" };
const platformChange = combatInput.gain("A12", promathia, platformPlayer);

function promathiaPlatformDriver() {
  const run = driver();
  const player = platformPlayer;
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  const first = run.request(run.log(100, combatInput.action("C4A7", promathia)));
  run.reply(150, first, {
    kind: "positions",
    positions: [{ actorId: player.id, sampledAtMs: 140, x: -831, y: -826 }],
  });
  const cast = combatInput.cast("C4B0", { id: "40000002", name: "Empty Thinker" });
  const northWest = cast.replace(":1.50:0:0:0:0", ":1.50:-831:-826:0:0");
  const northEast = cast.replace(":1.50:0:0:0:0", ":1.50:-808:-826:0:0");
  return { run, northWest, northEast };
}

it("suppresses platform calls during and after an unsuccessful refresh", () => {
  const { run, northWest, northEast } = promathiaPlatformDriver();
  expect(run.log(180, northEast).alerts).toEqual([]);
  run.log(200, platformChange);
  expect(run.log(210, northWest).alerts).toEqual([]);
  run.request(run.tick(700));
  run.tick(1700);
  expect(run.log(1800, northWest).alerts).toEqual([]);
});

it("uses only positions sampled after the latest platform change", () => {
  const { run, northWest, northEast } = promathiaPlatformDriver();
  run.log(1900, platformChange);
  const older = run.request(run.tick(2400));
  expect(older).toMatchObject({ notBeforeMs: 1900 });
  run.log(2450, platformChange);
  run.reply(2500, older, {
    kind: "positions",
    positions: [{ actorId: platformPlayer.id, sampledAtMs: 2440, x: -831, y: -826 }],
  });
  expect(run.log(2510, northWest).alerts).toEqual([]);

  const refresh = run.request(run.tick(2950));
  expect(refresh).toMatchObject({ notBeforeMs: 2450 });
  run.reply(3000, refresh, {
    kind: "positions",
    positions: [{ actorId: platformPlayer.id, sampledAtMs: 2990, x: -808, y: -826 }],
  });
  expect(run.log(3010, northWest).alerts).toEqual([]);
  expect(run.log(3020, northEast).alerts).toMatchObject([
    { messageKey: "global.clockwise", dueMs: 3020 },
  ]);
});

it("corrects Shinryu's opening only inside its ordinary sync window", () => {
  const run = driver();
  const boss = { id: "40000001", name: "Shinryu Paradox" };
  run.log(1000, "SystemLogMessage 29:80000001:7DC:0:1592:F");
  run.log(3000, combatInput.action("BFD1", boss));
  expect(run.upcoming()).toContainEqual({
    id: "king/arena/cosmic-breath-cosmic-tail-40132",
    remainingMs: 11200,
  });
  run.log(13200, combatInput.action("BFD4", boss));
  expect(run.upcoming()).toContainEqual({
    id: "king/arena/cosmic-breath-cosmic-tail-40289",
    remainingMs: 15700,
  });
});

it("preserves the order of Fire directions when a tether position is missing", () => {
  const run = driver();
  const boss = { id: "40000001", name: "Shantotto the Demon" };
  run.log(100, combatInput.cast("C418", boss));
  run.log(110, "271 10F:40000010:0:00:00:100:100:0");
  run.log(120, "Tether 23:40000010:Ley Line:40000011:Ley Line:0000:0000:017F:00000000:0000:0000");
  run.log(130, "271 10F:40000011:0:00:00:100:90:0");
  run.log(140, "271 10F:40000012:0:00:00:90:90:0");
  run.log(150, "Tether 23:40000011:Ley Line:40000012:Ley Line:0000:0000:0180:00000000:0000:0000");
  run.log(200, combatInput.cast("C419", boss));
  expect(run.log(300, combatInput.action("C419", boss)).alerts).toMatchObject([
    { messageKey: "nextCircle" },
  ]);
  run.log(2000, combatInput.cast("C41A", boss));
  expect(run.log(2100, combatInput.action("C41A", boss)).alerts).toMatchObject([
    { messageKey: "fireDirection", values: { direction: "W" } },
  ]);
});

it("collects Divine Spear headings before the original 500 ms call", () => {
  const run = driver();
  const boss = { id: "40000001", name: "Alexander Resurrected" };
  for (const [index, position] of [
    "0:360:0:0.785",
    "0:360:0:-0.785",
    "0:340:0:0",
    "0:380:0:0",
  ].entries()) {
    run.log(90 + index, `263 107:4000000${index + 2}:C3DF:${position}`);
  }
  run.log(100, combatInput.cast("C3DF", boss));
  expect(run.tick(599).alerts).toEqual([]);
  expect(run.tick(600).alerts).toMatchObject([
    { messageKey: "spearClose", values: { direction: "N" }, dueMs: 600 },
  ]);
  run.tick(10100);
  run.log(20000, combatInput.cast("C3DF", boss));
  expect(run.tick(20500).alerts).toMatchObject([{ messageKey: "avoidSpears" }]);
});

it("combines Malevolent Blessing with Wheel at the original six-second delay", async () => {
  const run = driver();
  const source = { id: "40000001", name: "Promathia" };
  run.log(100, combatInput.cast("C491", source));
  run.log(200, combatInput.action("C491", source));
  expect(run.log(400, combatInput.cast("C497", source)).alerts).toEqual([]);
  run.log(5000, combatInput.action("C497", source));
  expect(run.tick(6199).alerts).toEqual([]);
  const [alert] = run.tick(6200).alerts;
  expect(alert).toMatchObject({ messageKey: "wheelRight", dueMs: 6200 });
  if (alert?.speechKey === undefined) {
    throw new Error("Missing Wheel reminder");
  }
  const i18n = await content.createI18n("en", registration.catalogs);
  for (const [language, expected] of [
    ["en", "Out of Melee + Right"],
    ["ko", "근접범위 밖으로 + 오른쪽"],
  ] as const) {
    expect(content.translate(i18n, alert.messageKey, { language }).text).toBe(expected);
    expect(content.translate(i18n, alert.speechKey, { language }).text).toBe(expected);
  }
});

it("recovers Promathia at Deadly Rebirth and keeps the staggered Explosion calls", () => {
  const run = driver();
  const source = { id: "40000001", name: "Promathia" };
  run.log(100, combatInput.action("C4AB", source));
  run.log(200, combatInput.cast("C48E", source));
  run.log(300, combatInput.cast("C490", source));
  run.log(301, "263 107:40000002:C490:-820:-835:0:0");
  run.log(302, "263 107:40000003:C490:-820:-805:0:0");
  expect(run.tick(800).alerts).toMatchObject([
    { messageKey: "explosionPair", values: { first: "E", second: "W" }, dueMs: 800 },
  ]);
  run.log(3300, combatInput.cast("C490", source));
  run.log(3301, "263 107:40000002:C490:-807:-828:0:0");
  run.log(3302, "263 107:40000003:C490:-833:-813:0:0");
  expect(run.tick(4899).alerts).toEqual([]);
  expect(run.tick(4900).alerts).toMatchObject([
    { messageKey: "explosionPair", values: { first: "NW", second: "SE" }, dueMs: 4900 },
  ]);
});

it("advances through arena seals and resets on a wipe", () => {
  const run = driver();
  for (const [index, [seal, phase]] of [
    ["1594", "shantotto"],
    ["1597", "alexander"],
    ["1591", "promathia"],
    ["1592", "king"],
  ].entries()) {
    const frame = run.log(1000 + index * 600000, `SystemLogMessage 29:80000001:7DC:0:${seal}:F`);
    expect(frame.structured?.frame.phaseId).toBe(`${phase}/arena`);
  }
  const wiped = run.log(1810000, "SystemLogMessage 29:80000001:7DE:0:1592:F");
  expect(wiped.structured?.frame.phaseId).toBeUndefined();
});

it("keeps Penance active until five seconds after the laser hit", () => {
  const run = driver();
  const boss = { id: "40000001", name: "Promathia" };
  const link = { id: "40000002", name: "Link Of Promathia" };
  run.log(100, combatInput.cast("C49C", link));
  run.log(200, combatInput.action("C492", boss));
  run.log(5000, combatInput.action("C49C", link));
  expect(run.tick(6200).alerts).toMatchObject([{ messageKey: "bastionLasers" }]);
  run.tick(10000);
  run.log(12000, combatInput.action("C492", boss));
  expect(run.tick(18000).alerts).toMatchObject([{ messageKey: "bastion" }]);
});

it.each([
  [
    "alexander",
    combatInput.cast("C3E5", { id: "40000002", name: "Alexander Resurrected" }),
    142600,
    "perfect-defense-21485",
    5900,
  ],
  [
    "promathia",
    combatInput.action("C4A9", { id: "40000003", name: "Promathia" }),
    115200,
    "false-genesis-31238",
    8600,
  ],
] as const)(
  "recovers %s without its seal after game combat ends",
  (phase, anchor, offset, row, remainingMs) => {
    const run = driver();
    run.log(1000, "SystemLogMessage 29:80000001:7DC:0:1594:F");
    run.log(1100, "260 104:1:1:1:1");
    run.log(1200, "260 104:0:1:1:0");
    expect(run.current.structured?.frame.phaseId).toBe("shantotto/arena");
    run.log(1500, "260 104:0:0:0:1");
    expect(run.current.structured?.frame.running).toBe(false);
    expect(run.upcoming()).toEqual([]);
    run.log(2000, anchor);
    expect(run.current.structured?.frame.phaseId).toBe(`${phase}/arena`);
    expect(
      run.current.structured?.frame.clocks.some(({ originMs }) => originMs === 2000 - offset),
    ).toBe(true);
    expect(run.upcoming()).toContainEqual({ id: `${phase}/arena/${row}`, remainingMs });
  },
);

it("keeps the timeline when the first game-combat snapshot is out of combat", () => {
  const run = driver();
  run.log(1000, "SystemLogMessage 29:80000001:7DC:0:1594:F");
  run.log(1100, "260 104:0:0:1:1");
  expect(run.current.structured?.frame.phaseId).toBe("shantotto/arena");
});

it("keeps the timeline when the first snapshot after an observation gap is out of combat", () => {
  const run = driver();
  run.log(1000, "SystemLogMessage 29:80000001:7DC:0:1594:F");
  run.log(1100, "260 104:1:1:1:1");
  run.next({ kind: "combatStateUnavailable", elapsedMs: 1200 });
  run.log(1300, "260 104:0:0:1:1");
  expect(run.current.structured?.frame.phaseId).toBe("shantotto/arena");
});

it.each([
  ["1594", "shantotto", "Shantotto the Demon", "C410", 334800, "aero-dynamics-11994", 900],
  ["1597", "alexander", "Alexander Resurrected", "C3F3", 426900, "divine-bolt-22817", 100],
  ["1591", "promathia", "Promathia", "C48D", 475600, "earthbound-heaven-33320", 5100],
  ["1592", "king", "Hollow King", "C013", 504000, "burst-2-medium-43490", 2000],
] as const)(
  "corrects the next repeat prediction in %s (%s)",
  (seal, phase, name, ability, due, next, remainingMs) => {
    const run = driver();
    run.log(1000, `SystemLogMessage 29:80000001:7DC:0:${seal}:F`);
    // The first hit of the second iteration comes early. No boundary hit is supplied.
    run.log(1000 + due - 2000, combatInput.action(ability, { id: "40000001", name }));
    expect(run.current.structured?.frame.timelineError).toBeUndefined();
    expect(run.upcoming()).toContainEqual({ id: `${phase}/arena/loop/cycle/${next}`, remainingMs });
  },
);
