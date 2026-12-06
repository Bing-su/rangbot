import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const boss = { id: "40000001", name: "Excalibur" };

function enter(job: number = jobIds.WAR, logLanguage = "en") {
  const id = "ew-deep-dungeon-eureka-orthos-91-100";
  const entry = registry.find((candidate) => candidate.id === id);
  if (entry === undefined) {
    throw new Error("Missing Orthos floors 91–100");
  }
  const run = encounterDriver(entry, id, logLanguage);
  run.next(combatInput.zone(1, 0, "454"));
  run.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job });
  return run;
}

it.each([
  ["81B0", "Orthos Mining Drone", "global.getBehind"],
  ["806D", "Orthosystem γ", "global.getOut"],
  ["806C", "Orthosystem γ", "global.getIn"],
  ["8074", "Orthosystem α", "global.getBehind"],
  ["806A", "Orthodrone", "global.getOut"],
  ["8084", "Orthos Motherbit", "global.awayFromFront"],
  ["8099", "Servomechanical Orthotaur", "global.awayFromFront"],
  ["809A", "Servomechanical Orthotaur", "global.getOut"],
  ["808A", "Servomechanical Orthochimera", "global.goLeft"],
  ["808B", "Servomechanical Orthochimera", "global.goRight"],
  ["808C", "Servomechanical Orthochimera", "global.goFront"],
  ["808D", "Servomechanical Orthochimera", "global.getOut"],
  ["808E", "Servomechanical Orthochimera", "global.getUnder"],
  ["8070", "Orthos Mithridates", "global.getBehind"],
  ["8093", "Orthos Sphinx", "global.lookAway"],
  ["8091", "Orthos Sphinx", "global.getBehind"],
  ["807D", "Orthonaught", "global.awayFromFront"],
  ["8080", "Orthos Fitter", "global.lookAway"],
  ["7A60", "Excalibur", "global.getUnder"],
  ["7A5F", "Excalibur", "global.getOut"],
  ["7A65", "Excalibur", "global.getBehind"],
] as const)("warns at receipt for %s only from %s", (abilityId, name, messageKey) => {
  const run = enter();
  const source = { id: "40000001", name };
  expect(
    run.log(100, combatInput.cast(abilityId, { ...source, name: "Wrong caster" })).alerts,
  ).toEqual([]);
  expect(run.log(200, combatInput.cast(abilityId, source)).alerts).toMatchObject([
    { messageKey, severity: "alert", dueMs: 200 },
  ]);
});

it.each([
  [jobIds.WAR, "global.interruptOrOut"],
  [jobIds.WHM, "global.getOut"],
] as const)("uses localized High Voltage and job %s's interrupt capability", (job, messageKey) => {
  const run = enter(job, "ko");
  const source = { id: "40000002", name: "오르토스 시스템 γ" };
  const { alerts } = run.log(100, combatInput.cast("806E", source));
  expect(alerts).toMatchObject([{ messageKey, severity: "alert", dueMs: 100 }]);
  expect(alerts[0]?.values).toEqual(job === jobIds.WAR ? { target: source.name } : undefined);
});

it("distinguishes the recipient of Pounce Errant and stays generic when the recipient is absent", () => {
  const run = enter();
  const source = { id: "40000003", name: "Orthos Zaghnal" };
  expect(run.log(100, combatInput.cast("8078", source, player)).alerts).toMatchObject([
    { messageKey: "global.awayFromGroup", dueMs: 100 },
  ]);
  expect(run.log(200, combatInput.cast("8078", source, other)).alerts).toMatchObject([
    { messageKey: "global.awayFromPlayer", dueMs: 200, values: { player: other.name } },
  ]);
  expect(run.log(300, combatInput.cast("8078", source)).alerts).toMatchObject([
    { messageKey: "global.spread", dueMs: 300 },
  ]);
});

it.each([
  ["D52", "7A75", "getHitByIce", "getHitByIce", "avoidLines"],
  ["D53", "7A76", "getHitByFire", "avoidLines", "getHitByFire"],
] as const)(
  "keeps the observed local %s for all three Excalibur casts",
  (effect, divide, opposite, flame, frost) => {
    const run = enter();
    expect(run.log(100, combatInput.cast("7A79", boss)).alerts).toMatchObject([
      { messageKey: "global.aoe", dueMs: 100 },
    ]);
    run.log(200, combatInput.gain(effect, boss, player, "00", 30));
    for (const [at, abilityId, messageKey] of [
      [1000, divide, opposite],
      [5000, "7A61", flame],
      [9000, "7A62", frost],
    ] as const) {
      expect(run.log(at, combatInput.cast(abilityId, boss)).alerts).toMatchObject([
        { messageKey, severity: "alert", dueMs: at },
      ]);
    }
  },
);

it("clears the previous temperature when a new Paradoxum has no local gain", () => {
  const run = enter();
  run.log(100, combatInput.gain("D52", boss, player, "00", 30));
  expect(run.log(500, combatInput.cast("7A75", boss)).alerts).toMatchObject([
    { messageKey: "getHitByIce" },
  ]);
  run.log(1000, combatInput.cast("7A79", boss));
  run.log(1200, combatInput.gain("D53", boss, other, "00", 30));
  expect(run.log(1500, combatInput.cast("7A76", boss)).alerts).toEqual([]);
  expect(run.log(2000, combatInput.cast("7A61", boss)).alerts).toMatchObject([
    { messageKey: "checkTemperature", dueMs: 2000 },
  ]);
  expect(run.log(2500, combatInput.cast("7A62", boss)).alerts).toMatchObject([
    { messageKey: "checkTemperature", dueMs: 2500 },
  ]);
  run.log(3000, combatInput.gain("D53", boss, player, "00", 30));
  expect(run.log(3800, combatInput.cast("7A76", boss)).alerts).toMatchObject([
    { messageKey: "getHitByFire" },
  ]);
});

it("withholds an old temperature after expiry when the next Paradoxum and gain are both missing", () => {
  const run = enter();
  run.log(100, combatInput.gain("D52", boss, player, "00", 2));
  expect(run.log(2099, combatInput.cast("7A75", boss)).alerts).toMatchObject([
    { messageKey: "getHitByIce" },
  ]);
  expect(run.log(2100, combatInput.cast("7A76", boss)).alerts).toEqual([]);
  expect(run.log(2200, combatInput.cast("7A61", boss)).alerts).toMatchObject([
    { messageKey: "checkTemperature" },
  ]);
});

it.each([
  `StatusRemove 1E:D52:Effect:0.00:${boss.id}:${boss.name}:${player.id}:${player.name}:00:50000:50000`,
  "260 104:0:0:0:1",
  "Director 21:80034E6C:4000000F:B5D:00:00:00",
  "Director 21:80034E6C:40000010:B5D:00:00:00",
])("drops temperature on loss or encounter boundary %s", (boundary) => {
  const run = enter();
  run.log(50, "260 104:0:1:0:1");
  run.log(100, combatInput.gain("D52", boss, player, "00", 30));
  run.log(500, boundary);
  expect(run.log(1000, combatInput.cast("7A75", boss)).alerts).toEqual([]);
});
