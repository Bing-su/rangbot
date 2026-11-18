import { combatInput } from "$project/tests/helpers/combat-input";
import { type Driver, encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-eureka-occult-crescent-south-horn");
if (registration === undefined) {
  throw new Error("Missing South Horn");
}
const southHorn = registration;
const player = { id: "10000001", name: "Player" };
const ally = { id: "10000002", name: "Ally" };
const third = { id: "10000003", name: "Third" };
const fourth = { id: "10000004", name: "Fourth" };
const phobos = { id: "40000001", name: "Phobos" };
const nereid = { id: "40000002", name: "Nereid" };
const triton = { id: "40000003", name: "Triton" };
const mark = (id: string, target: typeof player) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;

function enter(language = "en", withSeal = true) {
  const run = encounterDriver(southHorn, "dead-stars-mechanics", language);
  run.next(combatInput.zone(1, 0, "4E4"));
  run.next({
    kind: "playerSnapshot",
    playerId: player.id,
    playerName: player.name,
    elapsedMs: 0,
    job: 19,
  });
  if (withSeal) {
    run.log(100, "SystemLogMessage 29:00:7DC:00:1451:00");
  }
  return run;
}

function action(
  id: string,
  source: typeof phobos,
  target: typeof player,
  sequence: number,
  xy?: readonly [number, number],
) {
  const fields = combatInput.action(id, source).split("|");
  fields[6] = target.id;
  fields[7] = target.name;
  fields[44] = sequence.toString(16);
  if (xy !== undefined) {
    fields[40] = String(xy[0]);
    fields[41] = String(xy[1]);
  }
  return fields.join("|");
}

function tells(run: Driver, first = 800, source = phobos) {
  const red = [
    [-785, 375],
    [-785, 345],
    [-815, 375],
    [-815, 345],
  ] as const;
  const blue = [
    [-815, 345],
    [-785, 375],
    [-785, 345],
    [-815, 375],
  ] as const;
  for (const [index, coordinates] of red.entries()) {
    const at = first + index * 2400;
    run.log(at, action("A5DF", source, source, 32 + index, coordinates));
    run.log(at + 20, action("A5DF", source, ally, 32 + index, coordinates));
    run.log(at + 30, action("A5E0", source, source, 64 + index, blue[index]));
  }
}

it("reads the Korean cast for recovery and previews the four jumps from unique action sequences", async () => {
  const run = enter("ko", false);
  const caster = { ...phobos, name: "포보스" };
  run.log(500, combatInput.gain("1159", caster, player, "02"));
  run.log(600, combatInput.cast("A5DD", caster));
  expect(run.session.structured?.frame.phaseId).toBe("dead-stars/opening");
  tells(run, 800, caster);
  const [preview] = run.session.alerts;
  expect(preview).toMatchObject({
    messageKey: "oozeRoute",
    values: { first: "NW", second: "SE", third: "SE", fourth: "E" },
  });
  expect(preview?.speechKey).toBeUndefined();
  if (preview === undefined) {
    throw new Error("Missing Frozen Fallout preview");
  }
  const i18n = await content.createI18n("ko", southHorn.catalogs);
  expect(
    content.translate(i18n, preview.messageKey, { values: preview.values ?? {} }),
  ).toMatchObject({
    text: "북서 => 남동 => 남동 => 동",
  });
});

it.each([
  ["opposite", "oozeDirection.W"],
  ["both", "oozeSoak"],
  ["dodged", "oozeSoak"],
])("uses the %s result at the original 100 ms deadline", (result, messageKey) => {
  const run = enter();
  run.log(500, combatInput.gain("1159", phobos, player, "01"));
  run.log(600, combatInput.cast("A5DD", phobos));
  tells(run);
  run.log(9000, combatInput.cast("A5E3", phobos));
  run.log(9010, combatInput.cast("A5E4", phobos));
  run.log(10000, action("A5E4", phobos, result === "dodged" ? ally : player, 100));
  if (result === "both") {
    run.log(10040, action("A5E3", phobos, player, 101));
  }
  expect(run.tick(10099).alerts).toEqual([]);
  const [alert] = run.tick(10100).alerts;
  expect(alert).toMatchObject({ dueMs: 10100, messageKey });
  expect(alert?.values?.direction).toBe(result === "opposite" ? undefined : "SE");
});

it("uses observed stack clearance and calls both remaining intercardinals", () => {
  const run = enter();
  run.log(500, combatInput.gain("1159", phobos, player, "01"));
  run.log(600, combatInput.cast("A5DD", phobos));
  tells(run);
  run.log(9000, combatInput.cast("A5E3", phobos));
  run.log(10000, action("A5E4", phobos, player, 100));
  run.tick(10100);
  run.log(10300, "StatusRemove 1E:1159:Effect:0.00:40000001:Phobos:10000001:Player:01:50000:50000");
  run.log(14400, combatInput.cast("A5E3", phobos));
  run.log(15400, action("A5E4", phobos, ally, 101));
  expect(run.tick(15500).alerts).toMatchObject([
    { messageKey: "oozeSafePair", values: { first: "SE", second: "NW" } },
  ]);
});

it("requires three distinct Firestrike casters and gathers the combined volley for 100 ms", () => {
  const run = enter();
  run.log(1000, action("A604", phobos, ally, 40));
  run.log(1010, action("A604", phobos, ally, 40));
  expect(run.log(1020, action("A604", nereid, third, 41)).alerts).toEqual([]);
  expect(run.log(1030, action("A604", triton, player, 42)).alerts).toMatchObject([
    { messageKey: "starsLineStackOnYou" },
  ]);

  run.log(6000, combatInput.cast("A605", phobos));
  run.log(6100, action("A607", phobos, player, 50));
  run.log(6120, action("A607", nereid, ally, 51));
  run.log(6130, action("A607", triton, third, 52));
  expect(run.tick(6229).alerts).toEqual([]);
  expect(run.tick(6230).alerts).toMatchObject([
    { messageKey: "starsLineStackAvoidCleave", dueMs: 6230 },
  ]);
});

it("prioritizes the local tank cleave over the other players' line-stack list", () => {
  const run = enter();
  run.log(1000, combatInput.cast("A605", phobos));
  run.log(1010, action("A607", phobos, ally, 100));
  run.log(1020, action("A607", nereid, third, 101));
  run.log(1030, action("A607", triton, fourth, 102));
  run.log(1050, mark("01D7", player));
  run.log(1060, mark("01D7", player));
  expect(run.log(1070, mark("01D7", ally)).alerts).toEqual([]);
  expect(run.log(1080, mark("01D7", third)).alerts).toMatchObject([
    { messageKey: "starsCleaveAvoidLineStack" },
  ]);
  expect(run.tick(1130).alerts).toEqual([]);
});

it("calls the opposite side for an Avalaunch tether and preserves the cast-relative knockback", () => {
  const run = enter();
  const ball = { id: "40000300", name: "Snowball" };
  run.log(200, combatInput.cast("A636", nereid));
  run.log(300, combatInput.cast("A5CE", nereid).replace(":1.50:", ":6.70:"));
  run.log(1000, `261 105:Add:${ball.id}:PosX:-800:PosY:340:PosZ:0`);
  expect(
    run.log(
      1050,
      `Tether 23:${ball.id}:${ball.name}:${player.id}:${player.name}:0000:0000:00F6:00000000:0000:0000`,
    ).alerts,
  ).toMatchObject([
    { messageKey: "snowballPersonalKnockback", severity: "alarm", values: { direction: "S" } },
  ]);
  expect(run.session.positionRequests).toEqual([]);
  expect(run.tick(6299).alerts).toEqual([]);
  expect(run.tick(6300).alerts).toMatchObject([{ messageKey: "global.knockback", dueMs: 6300 }]);
});
