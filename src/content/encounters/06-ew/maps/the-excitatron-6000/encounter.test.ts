import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const id = "ew-map-the-excitatron-6000";
const zoneId = "3E8";
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const sphinx = { id: "40000011", name: "Lucky Sphinx" };
const registration = registry.find((entry) => entry.id === id);
if (registration === undefined) {
  throw new Error("Missing The Excitatron 6000 registration");
}

const start = (language = "en") => {
  const run = encounterDriver(registration, id, language);
  run.next(combatInput.zone(1, 0, zoneId));
  return run;
};

function spawn(actorId: string, name: string, npcNameId: number) {
  return `AddCombatant 03:${actorId}:${name}:00:64:0000:00::${npcNameId}:1:100:100:0:0:0:0:0:0:0:0`;
}

it("announces the two rare monsters independently and the Mandragoras once per burst", () => {
  const run = start();
  const golem = run.log(100, spawn("40000001", "Rainbow Golem", 10834));
  const supporter = run.log(200, spawn("40000002", "Golden Supporter", 10833));
  const firstMandragora = run.log(300, spawn("40000003", "Exciting Onion", 10835));
  const nextMandragora = run.log(400, spawn("40000004", "Exciting Egg", 10836));
  const duplicate = run.log(1099, spawn("40000005", "Rainbow Golem", 10834));
  const newGolem = run.log(1100, spawn("40000006", "Rainbow Golem", 10834));
  expect(golem.alerts).toMatchObject([
    { messageKey: "rareSpawn", severity: "info", values: { name: "Rainbow Golem" } },
  ]);
  expect(supporter.alerts).toMatchObject([
    { messageKey: "rareSpawn", values: { name: "Golden Supporter" } },
  ]);
  expect(firstMandragora.alerts).toMatchObject([
    { messageKey: "mandragorasSpawn", severity: "info" },
  ]);
  expect(nextMandragora.alerts).toEqual([]);
  expect(duplicate.alerts).toEqual([]);
  expect(newGolem.alerts).toMatchObject([{ messageKey: "rareSpawn", dueMs: 1100 }]);
});

it.each([
  ["6D57", "global.goLeft"],
  ["6D55", "global.goRight"],
  ["6D5F", "global.getIn"],
  ["6D5D", "global.getOut"],
  ["6D5B", "global.goRight"],
  ["6D59", "global.goLeft"],
  ["6DBB", "global.getOut"],
  ["6DBA", "global.getIn"],
])("uses Lucky Face's cast ID %s without the reversal setup or buff", (abilityId, messageKey) => {
  const run = start("ko");
  const wrongSource = run.log(100, combatInput.cast(abilityId, sphinx));
  const face = { id: "40000012", name: "행운의 얼굴" };
  expect(wrongSource.alerts).toEqual([]);
  expect(run.log(200, combatInput.cast(abilityId, face)).alerts).toMatchObject([
    { messageKey, severity: "alert", dueMs: 200 },
  ]);
});

it("needs an identified personal target before warning about Heart on Fire III", () => {
  const run = start();
  const face = { id: "40000012", name: "Lucky Face" };
  expect(run.log(100, combatInput.cast("6D62", face, player)).alerts).toEqual([]);
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 200,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  expect(run.log(300, combatInput.cast("6D62", face, other)).alerts).toEqual([]);
  expect(run.log(400, combatInput.cast("6D62", face, player)).alerts).toMatchObject([
    { messageKey: "global.spread", severity: "info", dueMs: 400 },
  ]);
});

const frostCast = combatInput.cast("6D65", sphinx, undefined, { castTimeSeconds: 5 });
const frostGain = combatInput.gain("9EC", sphinx, player, "00", 3);

function startWithLocalPlayer() {
  const run = start();
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 1,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  return run;
}

it("warns two seconds before the Frost cast ends and coalesces its local gain", () => {
  const run = startWithLocalPlayer();
  expect(run.log(1000, frostCast).alerts).toEqual([]);
  expect(run.tick(3999).alerts).toEqual([]);
  expect(run.tick(4000).alerts).toMatchObject([
    {
      messageKey: "moveAround",
      speechKey: "moveAround",
      severity: "alert",
      dueMs: 4000,
      durationMs: 5000,
    },
  ]);
  expect(run.log(6000, frostGain).alerts).toEqual([]);
});

it("matches Frost packets whose caster IDs differ in case and padding", () => {
  const run = startWithLocalPlayer();
  const caster = { ...sphinx, id: "400000AB" };
  const cast = combatInput.cast("6D65", { ...caster, id: "00400000ab" }, undefined, {
    castTimeSeconds: 5,
  });
  run.log(1000, cast);
  expect(run.tick(4000).alerts).toMatchObject([{ messageKey: "moveAround", dueMs: 4000 }]);
  expect(run.log(6000, combatInput.gain("9EC", caster, player, "00", 3)).alerts).toEqual([]);
});

it("keeps oversized Frost caster IDs from creating a warning task", () => {
  const run = startWithLocalPlayer();
  const caster = { ...sphinx, id: "1400000AB" };
  const cast = combatInput.cast("6D65", caster, undefined, { castTimeSeconds: 5 });

  expect(run.log(1000, cast).logRuleTasks).toEqual([]);
  expect(run.tick(4000).alerts).toEqual([]);
  expect(run.failures).toMatchObject([{ hook: "logRule", reason: "exception" }]);
});

it("uses the local Freezing Up duration when the Frost cast is missing", async () => {
  const run = startWithLocalPlayer();
  expect(run.tick(999).alerts).toEqual([]);
  expect(run.log(1000, frostGain).alerts).toMatchObject([
    { messageKey: "moveAround", dueMs: 1000, durationMs: 3000 },
  ]);
  expect(run.log(1001, frostGain).alerts).toEqual([]);
  expect(run.log(4000, frostGain).alerts).toMatchObject([
    { messageKey: "moveAround", dueMs: 4000, durationMs: 3000 },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "moveAround", { language: "en" }).text).toBe("Move!");
  expect(content.translate(i18n, "moveAround", { language: "ko" }).text).toBe("움직이기!");
});

it("falls back after the previous cast warning has expired when the next cast is missing", () => {
  const run = startWithLocalPlayer();
  run.log(1000, frostCast);
  expect(run.tick(4000).alerts).toMatchObject([{ messageKey: "moveAround", dueMs: 4000 }]);
  expect(run.log(9000, frostGain).alerts).toMatchObject([
    { messageKey: "moveAround", dueMs: 9000, durationMs: 3000 },
  ]);
  expect(run.log(16000, frostCast).alerts).toEqual([]);
  expect(run.tick(19000).alerts).toMatchObject([{ messageKey: "moveAround", dueMs: 19000 }]);
});

it("uses an early Freezing Up gain immediately and cancels the scheduled cast warning", () => {
  const run = startWithLocalPlayer();
  run.log(1000, frostCast);
  const gain = run.log(3999, frostGain);
  expect(gain.alerts).toMatchObject([{ messageKey: "moveAround", dueMs: 3999, durationMs: 3000 }]);
  expect(gain.logRuleTasks).toEqual([]);
  expect(run.tick(4000).alerts).toEqual([]);
});

it("stays quiet without Frost evidence for this player", () => {
  const run = startWithLocalPlayer();
  const face = { id: "40000012", name: "Lucky Face" };
  run.log(1000, combatInput.gain("9EC", sphinx, other, "00", 3));
  run.log(2000, combatInput.gain("9EC", face, player, "00", 3));
  run.log(3000, combatInput.gain("4E6", sphinx, player, "00", 3));
  run.tick(6000);
  expect(run.alerts).toEqual([]);
});

it.each([
  ["combat entry", "260 104:0:0:0:0", "260 104:0:1:0:1"],
  ["combat exit", "260 104:0:1:0:1", "260 104:0:0:0:1"],
  ["wipe", "260 104:0:1:0:1", "Director 21:80000000:4000000F:00:00:00:00"],
])(
  "cancels a pending Frost warning on %s and accepts the next cast",
  (_name, initial, boundary) => {
    const run = start();
    run.log(100, initial);
    expect(run.log(1000, frostCast).logRuleTasks).toHaveLength(1);
    run.log(3999, boundary);
    expect(run.tick(4000).alerts).toEqual([]);
    run.log(6000, frostCast);
    expect(run.tick(9000).alerts).toMatchObject([{ messageKey: "moveAround", dueMs: 9000 }]);
  },
);

it("clears the previous Frost warning's deduplication after a wipe", () => {
  const run = startWithLocalPlayer();
  run.log(1000, frostCast);
  expect(run.tick(4000).alerts).toMatchObject([{ messageKey: "moveAround", dueMs: 4000 }]);
  run.log(5000, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.log(6000, frostGain).alerts).toMatchObject([
    { messageKey: "moveAround", dueMs: 6000, durationMs: 3000 },
  ]);
});
