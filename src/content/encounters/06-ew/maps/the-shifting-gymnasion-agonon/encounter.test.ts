import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const id = "ew-map-the-shifting-gymnasion-agonon";
const zoneId = "463";
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const registration = registry.find((entry) => entry.id === id);
if (registration === undefined) {
  throw new Error("Missing The Shifting Gymnasion Agonon registration");
}

const start = (language = "en") => {
  const run = encounterDriver(registration, id, language);
  run.next(combatInput.zone(1, 0, zoneId));
  return run;
};

function spawn(actorId: string, name: string, npcNameId: number) {
  return `AddCombatant 03:${actorId}:${name}:00:64:0000:00::${npcNameId}:1:100:100:0:0:0:0:0:0:0:0`;
}

it("coalesces Lampas and Lyssa spawns and announces a separate Mandragorai group", () => {
  const run = start();
  const lyssa = run.log(100, spawn("40000001", "Gymnasiou Lyssa", 12035));
  const alsoLampas = run.log(200, spawn("40000002", "Gymnasiou Lampas", 12034));
  const mandragora = run.log(300, spawn("40000003", "Gymnastic Eggplant", 12037));
  const nextMandragora = run.log(400, spawn("40000004", "Gymnastic Queen", 12040));
  const newLampas = run.log(1100, spawn("40000005", "Gymnasiou Lampas", 12034));
  expect(lyssa.alerts).toMatchObject([
    { messageKey: "rareSpawn", severity: "info", values: { name: "Gymnasiou Lyssa" } },
  ]);
  expect(alsoLampas.alerts).toEqual([]);
  expect(mandragora.alerts).toMatchObject([{ messageKey: "mandragorasSpawn", dueMs: 300 }]);
  expect(nextMandragora.alerts).toEqual([]);
  expect(newLampas.alerts).toMatchObject([
    { messageKey: "rareSpawn", values: { name: "Gymnasiou Lampas" } },
  ]);
});

it.each([
  { source: "Gymnasiou Satyros", first: "7DDB", sibling: "7DDD", messageKey: "avoidGreenNails" },
  { source: "Gymnasiou Satyros", first: "7DE1", sibling: "7DE0", messageKey: "global.getOut" },
  {
    source: "Gymnasiou Meganereis",
    first: "7E02",
    sibling: "7E01",
    messageKey: "global.knockback",
  },
  { source: "Verdant Plume", first: "7E11", sibling: "7E11", messageKey: "getUnderVerdantPlume" },
])(
  "coalesces clustered $messageKey casts and warns when only the later cast survives",
  ({ source, first, sibling, messageKey }) => {
    const run = start();
    const cast = (abilityId: string, sourceId: string) =>
      combatInput.cast(abilityId, { id: sourceId, name: source });
    expect(run.log(100, cast(first, "40000001")).alerts).toMatchObject([{ messageKey }]);
    expect(run.log(1099, cast(sibling, "40000002")).alerts).toEqual([]);
    expect(run.log(1100, cast(sibling, "40000003")).alerts).toMatchObject([
      { messageKey, dueMs: 1100 },
    ]);
  },
);

it("uses only the local marker target without knowing the prior summon", () => {
  const run = start();
  const marker = (target: typeof player, markerId = "006F") =>
    `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${markerId}:0000:0000:0000`;
  expect(run.log(100, marker(player)).alerts).toEqual([]);
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 200,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  expect(run.log(300, marker(other)).alerts).toEqual([]);
  expect(run.log(400, marker(player, "0070")).alerts).toEqual([]);
  expect(run.log(500, marker(player)).alerts).toMatchObject([
    { messageKey: "placeMarkerOnWall", severity: "alert" },
  ]);
});

it.each([
  ["7A6", "marchForward"],
  ["7A7", "marchBackward"],
  ["7A8", "marchLeft"],
  ["7A9", "marchRight"],
])("maps local Brainstorm effect %s even if its cast is missing", (effectId, messageKey) => {
  const run = start("ko");
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  const narkissos = { id: "40000001", name: "나르키소스" };
  const wrongSource = { id: "40000002", name: "김나시온 사자" };
  expect(run.log(100, combatInput.gain(effectId, wrongSource, player)).alerts).toEqual([]);
  expect(run.log(200, combatInput.gain(effectId, narkissos, other)).alerts).toEqual([]);
  expect(
    run.log(300, combatInput.gain(effectId.toLowerCase(), narkissos, player)).alerts,
  ).toMatchObject([{ messageKey, severity: "info", dueMs: 300 }]);
});

it.each([
  ["en", "Gymnasiou Acheloios", "Dodge Rotating Cleaves"],
  ["ko", "김나시온 아켈로오스", "회전하는 부채꼴 공격 피하기"],
])(
  "renders a rotation warning without asserting a fixed quadruple pattern in %s",
  async (language, source, text) => {
    const run = start(language);
    const actor = { id: "40000001", name: source };
    const double = run.log(100, combatInput.cast("7E19", actor));
    const quadruple = run.log(200, combatInput.cast("7E18", actor));
    expect(double.alerts).toMatchObject([{ messageKey: "global.leftThenRight" }]);
    expect(quadruple.alerts).toMatchObject([
      { messageKey: "dodgeRotatingCleaves", speechKey: "dodgeRotatingCleaves", severity: "alert" },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "dodgeRotatingCleaves").text).toBe(text);
  },
);

it("gives a generic, named or personal stack according to the observed target", () => {
  const run = start();
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  const lyssa = { id: "40000001", name: "Lyssa Chrysine" };
  expect(run.log(100, combatInput.cast("7E3A", lyssa)).alerts).toMatchObject([
    { messageKey: "global.stackMarker" },
  ]);
  expect(run.log(200, combatInput.cast("7E3A", lyssa, other)).alerts).toMatchObject([
    { messageKey: "global.stackOnPlayer", values: { player: "Other" } },
  ]);
  expect(run.log(300, combatInput.cast("7E3A", lyssa, player)).alerts).toMatchObject([
    { messageKey: "global.stackOnYou" },
  ]);
});

it.each([
  ["7E19", "Gymnasiou Acheloios", "global.leftThenRight", "Left", "Right", "왼쪽", "오른쪽"],
  ["7DF9", "Gymnasiou Styphnolobion", "outThenIn", "Out", "In", "밖으로", "안으로"],
  ["7E36", "Lyssa Chrysine", "outThenIn", "Out", "In", "밖으로", "안으로"],
  ["7E38", "Lyssa Chrysine", "inThenOut", "In", "Out", "안으로", "밖으로"],
])(
  "displays and speaks the ordered movements for %s",
  async (abilityId, name, key, enFirst, enSecond, koFirst, koSecond) => {
    const run = start();
    const [alert] = run.log(100, combatInput.cast(abilityId, { id: "40000001", name })).alerts;
    expect(alert?.messageKey).toBe(key);
    if (alert?.speechKey === undefined) {
      throw new Error("Expected audible movement guidance");
    }
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" }).text).toBe(`${enFirst} => ${enSecond}`);
    expect(content.translate(i18n, key, { language: "ko" }).text).toBe(`${koFirst} => ${koSecond}`);
    expect(content.translate(i18n, alert.speechKey, { language: "en" }).text).toBe(
      `${enFirst} then ${enSecond}`,
    );
    expect(content.translate(i18n, alert.speechKey, { language: "ko" }).text).toBe(
      `${koFirst} 그리고 ${koSecond}`,
    );
  },
);
