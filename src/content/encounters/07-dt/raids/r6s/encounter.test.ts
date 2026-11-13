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

it("ignores initial cloud movement, then calls the rotation after an explosion", () => {
  const run = driver();
  expect(
    run.log(
      100,
      "AddCombatant 03:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:110:90:0:0",
    ).alerts,
  ).toMatchObject([{ messageKey: "cloud", values: { dir: "NE" } }]);
  const move = "270 10E:40000020:0:0002:0014:111:91:0";
  expect(run.log(200, move).alerts).toEqual([]);
  run.log(
    300,
    "StartsCasting 14:40000020:Tempest Piece:A69B:Action:40000020:Tempest Piece:1.50:110:90:0:0",
  );
  expect(run.log(400, move).alerts).toMatchObject([
    { messageKey: "cloudCw", values: { dir: "S" } },
  ]);
  expect(run.log(500, move).alerts).toEqual([]);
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
