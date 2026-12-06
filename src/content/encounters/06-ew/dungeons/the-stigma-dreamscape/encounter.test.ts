import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "ew-dungeon-the-stigma-dreamscape");
if (entry === undefined) {
  throw new Error("Missing The Stigma Dreamscape registration");
}

const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other Player" };
const omega = { id: "40000001", name: "Proto-Omega" };
const missile = { id: "40000003", name: "Mark II Guided Missile" };
const stigma = { id: "40000004", name: "Stigma-4" };
const punch = { id: "40000005", name: "Proto-rocket Punch" };
const seal = (arena: string) => `SystemLogMessage 29:80000001:7DC:0:${arena}:F`;
const wipe = "SystemLogMessage 29:80000001:7DE:0:ED2:F";
const exit = "260 104:0:0:0:1";
const defeat = "Death 19:40000004:Stigma-4:10000001:Player";
const marker = (id: string, target: typeof player) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
const dragonSpawn = (x: number | "", name = "Hybrid Dragon") =>
  `03|2021-04-26T14:11:31.0200000-04:00|40000006|${name}|24|46|0000|28|Jenova|0|0|100|100|0|1000|0|0|${x}|0|0|0|c0e6f1c201e7285884fb6bf107c533ee`;
const start = (logLanguage = "en") => {
  const driver = encounterDriver(entry, "stigma", logLanguage);
  driver.next(combatInput.zone(1, 0, "3DA"));
  driver.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job: jobIds.WHM });
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  return driver;
};

it("keeps independent cast alerts with no seal or trustworthy timeline anchor", () => {
  const driver = start();
  const { alerts, structured } = driver.log(100, combatInput.cast("6320", omega));
  expect(alerts).toMatchObject([{ messageKey: "global.goLeft", dueMs: 100 }]);
  expect(structured?.frame.running).toBe(false);
  driver.log(65600, combatInput.action("6327", missile));
  expect(driver.upcoming()).toEqual([]);
  expect(driver.failures).toEqual([]);
});

it.each([0, 1])("restarts Iron Kiss once when the first received row is index %s", (firstIndex) => {
  const driver = start();
  driver.log(100, seal("ECF"));
  driver.log(65700, combatInput.action("6327", missile));
  const row = (targetIndex: number) =>
    combatInput.action("6327", missile, { actionSequence: "1234", targetIndex, targetCount: 3 });
  const first = driver.log(120500, row(firstIndex));
  expect(driver.upcoming()).toContainEqual(
    expect.objectContaining({ id: "proto-omega/rotation/electric-slide-730", remainingMs: 7400 }),
  );
  const later = driver.log(120501, row(firstIndex + 1));
  expect(later.structured?.frame.scopes.map(({ id }) => id)).toEqual(
    first.structured?.frame.scopes.map(({ id }) => id),
  );
  expect(driver.upcoming()).toContainEqual(
    expect.objectContaining({ id: "proto-omega/rotation/electric-slide-730", remainingMs: 7399 }),
  );
  expect(driver.failures).toEqual([]);
});

it.each([
  ["21 Plasmafodder", "6435", undefined],
  ["22 Plasmafodder", "6435", { targetIndex: 1, targetCount: 3 }],
  ["AI Takeover with no Plasmafodder", "6429", undefined],
  ["Multi-AI Takeover with no Plasmafodder", "6C4B", undefined],
] as const)("gates dragon spawn advice on %s rather than the seal", (_label, id, options) => {
  const driver = start();
  driver.log(100, seal("ED2"));
  expect(driver.log(200, dragonSpawn(25)).alerts).toEqual([]);
  driver.log(10000, combatInput.action(id, stigma, options));
  expect(driver.log(15000, dragonSpawn(25)).alerts).toMatchObject([
    { messageKey: "global.direction.E", severity: "info", dueMs: 15000 },
  ]);
  expect(driver.log(37000, dragonSpawn(-25)).alerts).toMatchObject([
    { messageKey: "global.direction.W", severity: "info", dueMs: 37000 },
  ]);
  expect(driver.log(148400, dragonSpawn("")).alerts).toMatchObject([
    { messageKey: "avoidDragonBreath", severity: "info", dueMs: 148400 },
  ]);
  expect(driver.failures).toEqual([]);
});

it("recovers dragon spawn advice without the seal and uses Korean actor aliases", () => {
  const driver = start("ko");
  driver.log(200, combatInput.action("6435", { ...stigma, name: "스티그마-4" }));
  const spawn = driver.log(300, dragonSpawn(-25, "혼종 드래곤"));
  expect(spawn.structured?.frame.running).toBe(false);
  expect(spawn.alerts).toMatchObject([{ messageKey: "global.direction.W" }]);
  expect(driver.failures).toEqual([]);
});

it.each([
  ["a wipe", wipe],
  ["combat exit", exit],
  ["the boss's defeat", defeat],
  ["a new seal with wipe and exit omitted", seal("ED2")],
])("clears engagement confirmation after %s", (_label, boundary) => {
  const driver = start();
  driver.log(100, seal("ED2"));
  driver.log(200, combatInput.action("6435", stigma));
  driver.log(3000, boundary);
  expect(driver.log(3500, dragonSpawn(-25)).alerts).toEqual([]);
  driver.log(4000, combatInput.action("6429", stigma));
  expect(driver.log(4500, dragonSpawn(25)).alerts).toMatchObject([
    { messageKey: "global.direction.E" },
  ]);
  expect(driver.failures).toEqual([]);
});

it.each([
  ["6432", "global.getIn"],
  ["6434", "global.getOut"],
])("delivers Electromagnetic Release %s four seconds before the effect", (id, key) => {
  const driver = start();
  const cast = combatInput.cast(id, stigma).replace(":1.50:", ":9.70:");
  expect(driver.log(100, cast).alerts).toEqual([]);
  expect(driver.tick(5799).alerts).toEqual([]);
  expect(driver.tick(5800).alerts).toMatchObject([{ messageKey: key, dueMs: 5800 }]);
  expect(driver.failures).toEqual([]);
});

it.each([
  "Death 19:400000AB:Stigma-4:10000001:Player",
  "RemoveCombatant 04:400000AB:Stigma-4:0:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0",
])("closes Stigma-4's engagement and pending release for a differently cased ID", (boundary) => {
  const driver = start();
  const boss = { ...stigma, id: "400000ab" };
  driver.log(100, seal("ED2"));
  driver.log(200, combatInput.action("6435", boss));
  driver.log(300, combatInput.cast("6434", boss).replace(":1.50:", ":9.70:"));
  driver.log(2000, boundary);
  expect(driver.log(2100, dragonSpawn(25)).alerts).toEqual([]);
  expect(driver.tick(6000).alerts).toEqual([]);
  expect(driver.failures).toEqual([]);
});

it.each([
  ["a wipe", wipe],
  ["combat exit", exit],
  ["the boss's defeat", defeat],
  ["a new seal with wipe and exit omitted", seal("ED2")],
])(
  "cancels pending Electromagnetic Release on %s even with no opening seal",
  (_label, boundary) => {
    const driver = start();
    const cast = combatInput.cast("6434", stigma).replace(":1.50:", ":9.70:");
    expect(driver.log(100, cast).alerts).toEqual([]);
    driver.log(2000, boundary);
    expect(driver.tick(5800).alerts).toEqual([]);
    expect(driver.failures).toEqual([]);
  },
);

it("distinguishes numbered, spread and stack markers by target", () => {
  const driver = start();
  expect(driver.log(100, marker("008B", other)).alerts).toEqual([]);
  expect(driver.log(200, marker("008B", player)).alerts).toMatchObject([
    { messageKey: "global.spread", severity: "info" },
  ]);
  expect(driver.log(300, marker("0121", player)).alerts).toMatchObject([
    { messageKey: "stackKnockbackSelf", severity: "info" },
  ]);
  expect(driver.log(400, marker("0121", other)).alerts).toMatchObject([
    { messageKey: "stackKnockbackPlayer", severity: "info", values: { target: "Other Player" } },
  ]);
  expect(driver.log(500, marker("0050", other)).alerts).toEqual([]);
  expect(driver.log(600, marker("0050", player)).alerts).toMatchObject([
    { messageKey: "sniperCannonSelf", severity: "alert", values: { num: 2 } },
  ]);
  expect(driver.failures).toEqual([]);
});

it("warns only the guided missile tether and Mindhack targets", () => {
  const driver = start();
  const tether = (target: typeof player) =>
    `Tether 23:${missile.id}:${missile.name}:${target.id}:${target.name}:0000:0000:0011:10029769:000F:0000`;
  expect(driver.log(100, tether(other)).alerts).toEqual([]);
  expect(driver.log(200, tether(player)).alerts).toMatchObject([
    { messageKey: "guidedMissileSelf", severity: "alert" },
  ]);
  expect(driver.log(300, combatInput.gain("7A7", stigma, other)).alerts).toEqual([]);
  expect(driver.log(400, combatInput.gain("7A7", stigma, player)).alerts).toMatchObject([
    { messageKey: "mindhackBack", severity: "info" },
  ]);
  expect(driver.failures).toEqual([]);
});

it("coalesces same-wave Rush casts and still warns on the next wave", () => {
  const driver = start();
  expect(driver.log(100, combatInput.cast("642D", punch)).alerts).toMatchObject([
    { messageKey: "avoidSideDashes", severity: "alert" },
  ]);
  const secondPunch = { ...punch, id: "40000007" };
  expect(driver.log(150, combatInput.cast("642D", secondPunch)).alerts).toEqual([]);
  expect(driver.log(90100, combatInput.cast("642D", secondPunch)).alerts).toMatchObject([
    { messageKey: "avoidSideDashes", severity: "alert" },
  ]);
  expect(driver.failures).toEqual([]);
});

it("renders uncertain timeline labels and parameterized warnings in both languages", async () => {
  const i18n = await content.createI18n("en", entry.catalogs);
  for (const [source, korean] of [
    ["Forward Interceptors/Rear Interceptors", "전방 요격 로켓/후방 요격 로켓"],
    ["Multi-AI Takeover", "복합 지원 요청"],
    ["Proto-wave Cannon?", "시험형 파동포?"],
    ["Tread x4", "돌격기동 x4"],
  ] as const) {
    expect(content.translateTimeline(i18n, source, { language: "en" }).text).toBe(source);
    expect(content.translateTimeline(i18n, source, { language: "ko" }).text).toBe(korean);
  }
  const values = { num: 2 };
  expect(content.translate(i18n, "sniperCannonSelf", { language: "en", values }).text).toBe(
    "#2 laser on YOU!",
  );
  expect(content.translate(i18n, "sniperCannonSelf", { language: "ko", values }).text).toBe(
    "레이저: 2번",
  );
});
