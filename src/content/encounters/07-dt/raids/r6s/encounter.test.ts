import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r6s");
if (entry === undefined) {
  throw new Error("Missing R6S");
}
const registration = entry;
const boss = { id: "40000001", name: "Sugar Riot" };
const player = { id: "10FF0001", name: "Player" };
const cast = (id: string) => combatInput.cast(id, boss);
const effect = (flags: string, location: string) => `257 101:800375A9:${flags}:${location}:00:0000`;
const tether = (id: string, source: string) =>
  `Tether 23:${source}:Drawing:${boss.id}:${boss.name}:0000:0000:${id}:10029769:000F:0000`;
function driver(job = 24) {
  const run = encounterDriver(registration, "r6s");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EB" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

it.each([
  [19, "1163", "A691", "blue.in"],
  [19, "1164", "A691", "red.out"],
  [24, "1163", "A692", "avoidCleave"],
])("selects Color Riot by job %i, tint %s and cast %s", (job, tint, id, messageKey) => {
  const run = driver(job);
  run.log(100, combatInput.gain(tint, boss, player));
  expect(run.log(200, cast(id)).alerts).toMatchObject([{ messageKey, dueMs: 200 }]);
});

it("remembers Color Clash and warns eighteen seconds after receipt", () => {
  const run = driver();
  expect(run.log(100, cast("A68D")).alerts).toMatchObject([{ messageKey: "storedPartners" }]);
  expect(run.tick(18099).alerts).toEqual([]);
  expect(run.tick(18100).alerts).toMatchObject([
    { messageKey: "global.stackWithPartner", dueMs: 18100 },
  ]);
});

it("does not assign Color Riot to an unknown role", () => {
  const run = driver(0);
  run.log(100, combatInput.gain("1163", boss, player));
  const frame = run.log(200, cast("A691"));
  expect(frame.alerts).toEqual([]);
  expect(frame.ruleTrace.some(({ reason }) => reason === "insufficientEvidence")).toBe(true);
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 300,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  expect(run.log(400, cast("A691")).alerts).toMatchObject([{ messageKey: "blue.in", dueMs: 400 }]);
});

it("keeps generic tank advice when the tint is missing", () => {
  const run = driver(19);
  expect(run.log(100, cast("A691")).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou", dueMs: 100 },
  ]);
});

it.each([19, 24])("keeps Heating Up identity and expiry timing for job %i", (job) => {
  const run = driver(job);
  const other = { ...player, id: "10FF0002" };
  expect(run.log(100, combatInput.gain("1166", boss, other, "00", 20)).alerts).toEqual([]);
  expect(run.log(200, combatInput.gain("1166", boss, player, "00", 20)).alerts).toMatchObject(
    job === 24 ? [] : [{ messageKey: "defamationLater", dueMs: 200, severity: "info" }],
  );
  expect(run.tick(15199).alerts).toEqual([]);
  expect(run.tick(15200).alerts).toMatchObject([
    { messageKey: "defamation", dueMs: 15200, severity: "alert", countdownMs: 5000 },
  ]);
  run.log(16000, combatInput.gain("1166", boss, player, "00", 20));
  run.log(17000, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.tick(31000).alerts).toEqual([]);
});

it.each([true, false])("resolves Double Style only with both actor positions: %s", (complete) => {
  const run = driver();
  run.log(100, cast("93CA"));
  run.log(200, "271 10F:40000010:0:00:00:100:85:0");
  if (complete) {
    run.log(300, "271 10F:40000011:0:00:00:85:100:0");
  }
  expect(run.log(400, tether("013F", "40000010")).alerts).toEqual([]);
  const frame = run.log(500, tether("0140", "40000011"));
  expect(frame.alerts).toMatchObject(
    complete ? [{ messageKey: "launch", values: { start: "SW", safe: "NE" } }] : [],
  );
  expect(frame.ruleTrace.some(({ reason }) => reason === "insufficientEvidence")).toBe(!complete);
  expect(run.log(600, tether("0140", "40000012")).alerts).toEqual([]);
});

it("retains Double Style placements beyond thirty seconds and through ordinary movement", () => {
  const run = driver();
  run.log(100, "271 10F:40000010:0:00:00:100:85:0");
  run.log(200, "271 10F:40000011:0:00:00:85:100:0");
  run.log(300, "270 10E:40000010:0:0002:0014:100:115:0");
  run.log(400, "261 105:Change:40000011:PosX:115:PosY:100:PosZ:0:Heading:0");
  run.log(31000, cast("93CA"));
  run.log(31100, tether("013F", "40000010"));
  expect(run.log(31200, tether("0140", "40000011")).alerts).toMatchObject([
    { messageKey: "launch", dueMs: 31200, values: { start: "SW", safe: "NE" } },
  ]);
});

it.each([
  "261 105:Remove:40000010",
  "261 105:Add:40000010:BNpcID:1",
  "RemoveCombatant 04:40000010:Drawing:0:64:0000:0::0:0:1:1:0:0:0:0:100:85:0:0",
  "AddCombatant 03:40000010:Drawing:0:64:0000:0::0:0:1:1:0:0:0:0:100:85:0:0",
])("clears placement and a collected tether after %s", (change) => {
  const run = driver();
  run.log(100, cast("93CA"));
  run.log(200, "271 10F:40000010:0:00:00:100:85:0");
  run.log(300, "271 10F:40000011:0:00:00:85:100:0");
  run.log(400, tether("013F", "40000010"));
  run.log(500, change);
  expect(run.log(600, tether("0140", "40000011")).alerts).toEqual([]);
  const missing = run.log(700, tether("013F", "40000010"));
  expect(missing.alerts).toEqual([]);
  expect(missing.ruleTrace.some(({ reason }) => reason === "insufficientEvidence")).toBe(true);
  run.log(800, "271 10F:40000010:0:00:00:100:85:0");
  run.log(900, cast("93CA"));
  run.log(1000, tether("013F", "40000010"));
  expect(run.log(1100, tether("0140", "40000011")).alerts).toMatchObject([
    { messageKey: "launch", values: { safe: "NE" } },
  ]);
});

it("invalidates an older placement when a new teleport has no bearing", () => {
  const run = driver();
  run.log(100, cast("93CA"));
  run.log(200, "271 10F:40000010:0:00:00:100:85:0");
  run.log(300, "271 10F:40000011:0:00:00:85:100:0");
  run.log(400, "271 10F:40000010:0:00:00:100:100:0");
  run.log(500, tether("013F", "40000010"));
  expect(run.log(600, tether("0140", "40000011")).alerts).toEqual([]);
});

it("does not restore pre-wipe placements when the next Double Style starts", () => {
  const run = driver();
  run.log(100, "271 10F:40000010:0:00:00:100:85:0");
  run.log(200, "271 10F:40000011:0:00:00:85:100:0");
  run.log(300, "Director 21:80000000:4000000F:00:00:00:00");
  run.log(400, cast("93CA"));
  run.log(500, tether("013F", "40000010"));
  const frame = run.log(600, tether("0140", "40000011"));
  expect(frame.alerts).toEqual([]);
  expect(frame.ruleTrace.some(({ reason }) => reason === "insufficientEvidence")).toBe(true);
});

it.each([
  [110, 90, 111, 91, "NE", "cloudCw", "S"],
  [110, 90, 109, 89, "NE", "cloudCcw", "NW"],
  [90, 90, 91, 89, "NW", "cloudCw", "NE"],
  [90, 90, 89, 91, "NW", "cloudCcw", "S"],
  [100, 110, 99, 110, "S", "cloudCw", "NW"],
  [100, 110, 101, 110, "S", "cloudCcw", "NE"],
] as const)(
  "tracks cloud rotation from (%i, %i) towards (%i, %i)",
  (x, y, moveX, moveY, spawn, messageKey, dir) => {
    const run = driver();
    expect(
      run.log(
        100,
        `AddCombatant 03:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:${x}:${y}:0:0`,
      ).alerts,
    ).toMatchObject([{ messageKey: "cloud", values: { dir: spawn } }]);
    const move = `270 10E:40000020:0:0002:0014:${moveX}:${moveY}:0`;
    expect(run.log(200, move).alerts).toEqual([]);
    run.log(
      300,
      `StartsCasting 14:40000020:Tempest Piece:A69B:Action:40000020:Tempest Piece:1.50:${x}:${y}:0:0`,
    );
    expect(run.log(400, move).alerts).toMatchObject([{ messageKey, dueMs: 400, values: { dir } }]);
    expect(run.log(500, move).alerts).toEqual([]);
  },
);

it("stops cloud rotation advice after the fifth explosion", () => {
  const run = driver();
  run.log(
    100,
    "AddCombatant 03:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:110:90:0:0",
  );
  for (let explosion = 1; explosion <= 5; explosion += 1) {
    run.log(
      explosion * 1000,
      "StartsCasting 14:40000020:Tempest Piece:A69B:Action:40000020:Tempest Piece:1.50:110:90:0:0",
    );
    expect(
      run.log(explosion * 1000 + 100, "270 10E:40000020:0:0002:0014:111:91:0").alerts,
    ).toMatchObject(explosion < 5 ? [{ messageKey: "cloudCw" }] : []);
  }
});

it.each([
  "RemoveCombatant 04:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:110:90:0:0",
  "Director 21:80000000:4000000F:00:00:00:00",
])("clears cloud evidence on %s", (reset) => {
  const run = driver();
  const spawn =
    "AddCombatant 03:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:110:90:0:0";
  run.log(100, spawn);
  run.log(
    200,
    "StartsCasting 14:40000020:Tempest Piece:A69B:Action:40000020:Tempest Piece:1.50:110:90:0:0",
  );
  run.log(300, reset);
  expect(run.log(400, "270 10E:40000020:0:0002:0014:111:91:0").alerts).toEqual([]);
  expect(run.log(500, spawn).alerts).toMatchObject([
    { messageKey: "cloud", values: { dir: "NE" } },
  ]);
});

it("does not carry the first-wave tower boundary or partial locations across a wipe", () => {
  const run = driver();
  run.log(100, effect("00080004", "49"));
  for (const location of ["59", "5A", "5B", "5C", "5D", "5E", "5F"]) {
    run.log(200, effect("00020001", location));
  }
  run.log(300, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.log(400, effect("00020001", "60")).alerts).toEqual([]);
  run.log(500, effect("00080004", "49"));
  expect(run.log(600, effect("00020001", "60")).alerts).toEqual([]);
  for (const location of ["49", "4A", "4B", "59", "5A", "5B"]) {
    run.log(700, effect("00020001", location));
  }
  expect(run.log(800, effect("00020001", "4C")).alerts).toMatchObject([{ messageKey: "towersNW" }]);
});

it("waits for eight distinct second-wave tower locations", () => {
  const run = driver();
  expect(run.log(100, effect("00020001", "49")).alerts).toEqual([]);
  run.log(200, effect("00080004", "49"));
  for (const location of ["59", "59", "5A", "5B", "5C", "5D", "5E", "5F"]) {
    expect(run.log(300, effect("00020001", location)).alerts).toEqual([]);
  }
  expect(run.log(400, effect("00020001", "60")).alerts).toMatchObject([
    { messageKey: "towersSouth" },
  ]);
  expect(run.log(500, effect("00020001", "49")).alerts).toEqual([]);
});
