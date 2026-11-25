import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-necron-ex");
if (registration === undefined) {
  throw new Error("Missing Necron's Embrace");
}
const entry = registration;
const boss = { id: "40000001", name: "Necron" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(job: number = jobIds.WHM, language = "en") {
  const run = encounterDriver(entry, "necron-ex", language);
  run.next(combatInput.zone(1, 0, "510"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function marker(id: string, target = boss, data0 = "0000") {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:${data0}:0000:0000`;
}

function soloAdd(baseId: string) {
  return `AddCombatant 03:400000AB:Icy Hands:00:64:0000:00::14095:${baseId}:1:1:0:0:0:0:100:100:0:0`;
}

function position(id: string, x: number, y: number) {
  return `271 10F:${id}:0:00:00:${x}:${y}:0`;
}

function tether(id: string) {
  return `Tether 23:${id}:Hand:${player.id}:${player.name}:0000:0000:0066:0000:0000:0000`;
}

function action(abilityId: string, target = player) {
  const fields = combatInput.action(abilityId, boss).split("|");
  fields[0] = "22";
  fields[6] = target.id;
  fields[7] = target.name;
  return fields.join("|");
}

it.each([
  ["18701", "dps", "choking-grasp-4055", 5500],
  ["18702", "healer", "necrotic-pulse-6055", 5500],
  ["18703", "tank", "spreading-fear-8102", 10200],
])("selects the %s solo clock and rejoins the specter schedule", (baseId, role, first, at) => {
  const run = driver();
  run.log(100, "260 104:0:0:1:0");
  expect(run.log(200, "260 104:0:1:0:1").structured?.frame.phaseId).toBe("fight/opening");
  expect(run.log(270700, soloAdd(baseId)).structured?.frame.phaseId).toBe("fight/solo-" + role);
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + first))?.remainingMs).toBe(at);
  expect(run.log(322000, combatInput.cast("AE3E", boss)).structured?.frame.phaseId).toBe(
    "fight/specters",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/specter-of-death-10050"))?.remainingMs).toBe(
    5000,
  );
});

it("recovers the stopped timeline on unique actions in Korean and wipes", () => {
  const run = driver(jobIds.WHM, "ko");
  const necron = { ...boss, name: "영원한 어둠" };
  expect(run.log(100, combatInput.action("AE24", necron)).structured?.frame.phaseId).toBe(
    "fight/opening",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/inevitability-2608"))?.remainingMs).toBe(
    10100,
  );
  expect(run.log(200, wipe).structured?.frame.phaseId).toBeUndefined();
  expect(run.log(300, combatInput.cast("AE3E", necron)).structured?.frame.phaseId).toBeUndefined();
  expect(run.log(400, combatInput.action("AE33", necron)).structured?.frame.phaseId).toBe(
    "fight/specters",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/memento-mori-11382"))?.remainingMs).toBe(
    7100,
  );
});

it("reads the personal Blue Shockwave target from data0 and warns other tanks", () => {
  const healer = driver();
  expect(healer.log(100, marker("0267", boss, other.id)).alerts).toEqual([]);
  expect(healer.log(200, marker("0267", boss, player.id)).alerts).toMatchObject([
    { messageKey: "global.tankBuster", severity: "info" },
  ]);
  expect(driver(jobIds.PLD).log(100, marker("0267", boss, other.id)).alerts).toHaveLength(1);
});

it("keeps cast-relative baiting and personal tower reminders on area effects", () => {
  const run = driver();
  const cast = combatInput.cast("AE06", boss).replace(":1.50:", ":5.00:");
  expect(run.log(100, cast).alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: 100 }]);
  expect(run.tick(3099).alerts).toEqual([]);
  expect(run.tick(3100).alerts).toMatchObject([{ messageKey: "baitHand", dueMs: 3100 }]);
  run.log(4000, action("AF13", other));
  run.log(4100, action("AF13"));
  expect(run.tick(8099).alerts).toEqual([]);
  expect(run.tick(8100).alerts).toMatchObject([{ messageKey: "soakNextTower", dueMs: 8100 }]);
});

it("keeps the last Grand Cross bait on the first hit's 26.5-second clock", () => {
  const run = driver();
  expect(run.log(100, action("AE18")).alerts).toMatchObject([{ messageKey: "global.baitPuddles" }]);
  expect(run.log(101, action("AE18", other)).alerts).toEqual([]);
  expect(run.tick(26599).alerts).toEqual([]);
  expect(run.tick(26600).alerts).toMatchObject([
    { messageKey: "baitThenIntercards", dueMs: 26600 },
  ]);
});

it("uses delayed hand observations for the first Specter and Circle of Lives", () => {
  const run = driver();
  run.log(100, combatInput.cast("AE3E", boss));
  run.log(110, tether("40000010"));
  run.log(120, tether("40000011"));
  run.log(130, position("40000010", 100, 90));
  run.log(140, position("40000011", 100, 110));
  expect(run.tick(1099).alerts).toEqual([]);
  expect(run.tick(1100).alerts).toMatchObject([
    { messageKey: "specterSpread", dueMs: 1100, values: { row: "middle" } },
  ]);
  run.log(1200, combatInput.cast("AE38", boss));
  run.log(1300, position(boss.id, 90, 90));
  expect(run.tick(1399).alerts).toEqual([]);
  expect(run.tick(1400).alerts).toMatchObject([
    { messageKey: "circle.NW", dueMs: 1400, durationMs: 6500 },
  ]);
});

it("keeps the source's two different hand timings for the second and third circles", () => {
  const run = driver();
  run.log(100, tether("40000010"));
  run.log(110, position("40000010", 100, 90));
  run.log(200, position(boss.id, 90, 90));
  run.log(1000, combatInput.cast("AE38", boss));
  run.tick(1200);
  run.log(2000, combatInput.cast("AE38", boss));
  expect(run.tick(2200).alerts).toMatchObject([
    { messageKey: "circleThenDodge", values: { direction: "NW" } },
  ]);
  run.log(3000, combatInput.cast("AE38", boss));
  expect(run.tick(3200).alerts).toMatchObject([
    { messageKey: "waitThenCircle", values: { direction: "NW" } },
  ]);
});

const wisps = ["3B8", "3B9", "3BA", "3BB"].map((count, index) => ({
  count,
  id: "4000002" + index,
  name: "Azure Aether",
}));

function cropEvidence(run: ReturnType<typeof driver>) {
  for (const [index, id] of ["025C", "025D", "025E", "025F"].entries()) {
    run.log(100 + index, marker(id));
  }
  for (const [index, wisp] of wisps.entries()) {
    run.log(200 + index, combatInput.gain("808", boss, wisp, wisp.count));
  }
  return run.request();
}

function cropReply(heights: readonly (number | undefined)[], sampledAtMs: number) {
  return {
    kind: "positions" as const,
    positions: wisps.map(({ id }, index) => {
      const z = heights[index];
      const point = { actorId: id, x: 100, y: 100, sampledAtMs };
      return z === undefined ? point : { ...point, z };
    }),
  };
}

it("rotates the four recorded reaping directions from a fresh height sample", async () => {
  const run = driver();
  const request = cropEvidence(run);
  expect(request).toMatchObject({ actorIds: wisps.map(({ id }) => id) });
  expect(run.reply(210, request, cropReply([10, 10, 0, 10], 210)).alerts).toEqual([]);
  const [alert] = run.log(300, combatInput.cast("B06F", boss)).alerts;
  expect(alert).toMatchObject({ messageKey: "cropOrder", dueMs: 300, durationMs: 18000 });
  const [english, korean] = await Promise.all([
    content.createI18n("en", entry.catalogs),
    content.createI18n("ko", entry.catalogs),
  ]);
  const options = { values: alert?.values };
  expect(content.translate(english, "cropOrder", options)).toMatchObject({
    text: "Middle => Sides => Out => In + Healer Groups",
  });
  expect(content.translate(korean, "cropOrder", options)).toMatchObject({
    text: "중앙 => 양옆으로 => 밖으로 => 안으로 + 힐러 그룹",
  });
});

it.each([
  [10, 10, 0, undefined],
  [10, 10, 0, 3],
  [10, 10, 10, 10],
])("keeps the crop sequence unresolved with heights %s %s %s %s", (...heights) => {
  const run = driver();
  const request = cropEvidence(run);
  expect(run.reply(210, request, cropReply(heights, 210)).alerts).toEqual([]);
  expect(run.log(300, combatInput.cast("B070", boss)).alerts).toEqual([]);
});

it("keeps the hand instruction on the seventh circle after Mass Macabre recovery", () => {
  const run = driver();
  const sphere = { id: "40000020", name: "Sphere" };
  run.log(1000, combatInput.action("AE33", boss));
  run.log(1100, position("40000010", 100, 90));
  run.log(1150, position(sphere.id, 110, 90));
  run.log(1200, tether("40000010"));
  run.log(1300, combatInput.cast("AE3E", boss));
  run.tick(2300);
  run.log(2500, combatInput.cast("AE38", sphere));
  expect(run.tick(2700).alerts).toMatchObject([{ messageKey: "circle.NE" }]);
  run.log(4500, combatInput.cast("AE38", sphere));
  expect(run.tick(4700).alerts).toMatchObject([
    { messageKey: "circleLean", values: { direction: "NE", toward: "middle" } },
  ]);
});
