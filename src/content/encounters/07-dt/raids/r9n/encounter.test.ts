import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r9n");
if (registration === undefined) {
  throw new Error("Missing r9n");
}
const entry = registration;
const player = { id: "10FF0001", name: "Player" };
function driver(job = 24) {
  const run = encounterDriver(entry, "r9n");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "528" });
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
  { y: 106, deadline: 4200, key: "batInner", en: "Away from bats W/???", ko: "박쥐 피하기 서/???" },
  {
    y: 112,
    deadline: 9800,
    key: "batMiddle",
    en: "Away from bats W/???/???",
    ko: "박쥐 피하기 서/???/???",
  },
])(
  "preserves the known direction in an incomplete $key wave",
  async ({ y, deadline, key, en, ko }) => {
    const run = driver();
    run.log(100, `271 10F:40000010:${-Math.PI / 2}:00:00:100:${y}:0`);
    run.log(100, "273 111:40000010:0197:11D1:0:0:0");
    run.log(100, "273 111:40000011:0197:11D1:0:0:0");
    expect(run.tick(deadline - 1).alerts.some((alert) => alert.messageKey === key)).toBe(false);
    const [alert] = run.tick(deadline).alerts;
    expect(alert).toMatchObject({
      messageKey: key,
      speechKey: key,
      dueMs: deadline,
      severity: "info",
      values: { first: "W", second: "Unknown" },
    });
    if (alert === undefined) {
      throw new Error("Missing bat guidance");
    }
    const locale = await content.createI18n("en", entry.catalogs);
    expect(content.translate(locale, key, { values: alert.values, language: "en" }).text).toBe(en);
    expect(content.translate(locale, key, { values: alert.values, language: "ko" }).text).toBe(ko);
  },
);

it("classifies each flail's range from its own position", () => {
  const run = driver();
  expect(run.log(100, "263 107:40000010:B33B:90:95:0:0").alerts).toEqual([]);
  expect(run.log(200, "263 107:40000011:B33B:115:115:0:0").alerts).toMatchObject([
    { messageKey: "flails", values: { first: "NW", second: "SE", range1: "Near", range2: "Far" } },
  ]);
  expect(run.log(300, "263 107:40000012:B33B:90:95:0:0").alerts).toEqual([]);
});

it("clears delayed bat guidance and an incomplete flail pair on wipe", () => {
  const run = driver();
  run.log(100, "273 111:40000010:0197:11D1:0:0:0");
  run.log(150, "263 107:40000010:B33B:90:95:0:0");
  run.log(200, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.tick(13400).alerts).toEqual([]);
  expect(run.log(14000, "263 107:40000011:B33B:115:115:0:0").alerts).toEqual([]);
  expect(run.log(14500, "263 107:40000012:B33B:90:95:0:0").alerts).toMatchObject([
    { messageKey: "flails", values: { first: "SE", second: "NW", range1: "Far", range2: "Near" } },
  ]);
  expect(run.failures).toEqual([]);
});

it("retains Blast Beat timing when bat positions are missing", () => {
  const run = driver();
  run.log(100, "273 111:40000010:0197:11D1:0:0:0");
  expect(run.tick(4199).alerts).toEqual([]);
  expect(run.tick(4200).alerts).toMatchObject([
    { messageKey: "avoidBats", durationMs: 5500, dueMs: 4200 },
  ]);
  expect(run.tick(9800).alerts).toMatchObject([
    { messageKey: "avoidBats", durationMs: 3400, dueMs: 9800 },
  ]);
  expect(run.tick(13300).alerts).toMatchObject([
    { messageKey: "middle", severity: "alert", durationMs: 3400, dueMs: 13300 },
  ]);
});

it("keeps generic bat advice when coordinates do not establish rotation", () => {
  const run = driver();
  for (const id of ["40000010", "40000011"]) {
    run.log(100, `261 105:Change:${id}:PosX:100:PosY:106:PosZ:0`);
    run.log(100, `273 111:${id}:0197:11D1:0:0:0`);
  }
  expect(run.tick(4200).alerts).toMatchObject([
    { messageKey: "avoidBats", severity: "info", durationMs: 5500, dueMs: 4200 },
  ]);
  expect(run.failures).toEqual([]);
});

it("projects both bat rotations, preserves ring deadlines and consumes each wave's evidence", () => {
  const run = driver();
  // Cardinal starting positions turn approximately a quarter-circle before each blast.
  const bats = [
    { id: "40000010", x: 100, y: 106, headings: [-Math.PI / 2, Math.PI / 2] },
    { id: "40000011", x: 106, y: 100, headings: [Math.PI, 0] },
    { id: "40000012", x: 100, y: 112, headings: [Math.PI / 2, -Math.PI / 2] },
    { id: "40000013", x: 112, y: 100, headings: [0, Math.PI] },
    { id: "40000014", x: 88, y: 100, headings: [Math.PI, 0] },
  ];
  for (const [wave, expected] of [
    { inner: { first: "W", second: "N" }, middle: { first: "E", second: "S", third: "N" } },
    { inner: { first: "E", second: "S" }, middle: { first: "W", second: "N", third: "S" } },
  ].entries()) {
    const atMs = 100 + wave * 20000;
    for (const { id, x, y, headings } of bats) {
      run.log(atMs, `271 10F:${id}:${headings[wave]}:00:00:${x}:${y}:0`);
      run.log(atMs, `273 111:${id}:0197:11D1:0:0:0`);
    }
    for (const cue of [
      { delayMs: 4100, messageKey: "batInner", durationMs: 5500, values: expected.inner },
      { delayMs: 9700, messageKey: "batMiddle", durationMs: 3400, values: expected.middle },
      { delayMs: 13200, messageKey: "middle", severity: "alert", durationMs: 3400 },
    ]) {
      const { delayMs, ...alert } = cue;
      expect(run.tick(atMs + delayMs - 1).alerts).toEqual([]);
      expect(run.tick(atMs + delayMs).alerts).toMatchObject([{ ...alert, dueMs: atMs + delayMs }]);
    }
  }
  run.log(40100, "273 111:40000099:0197:11D1:0:0:0");
  expect(run.tick(44200).alerts).toMatchObject([{ messageKey: "avoidBats", dueMs: 44200 }]);
  expect(run.tick(49800).alerts).toMatchObject([{ messageKey: "avoidBats", dueMs: 49800 }]);
  expect(run.failures).toEqual([]);
});

it("warns immediately for Half Moon and distinguishes max melee versions", () => {
  const run = driver();
  const boss = { id: "40000001", name: "Vamp Fatale" };
  expect(run.log(100, combatInput.cast("BEB7", boss)).alerts).toMatchObject([
    { messageKey: "global.rightThenLeft", dueMs: 100 },
  ]);
  expect(run.log(200, combatInput.cast("BEB8", boss)).alerts).toMatchObject([
    { messageKey: "rightMax", dueMs: 200 },
  ]);
});

it.each(["B348", "B362", "B363"])(
  "%s preserves the source's personal spread severity and timing",
  (abilityId) => {
    const run = driver();
    const boss = { id: "40000001", name: "Vamp Fatale" };
    expect(run.log(100, combatInput.cast(abilityId, boss, player)).alerts).toMatchObject([
      {
        messageKey: "global.spread",
        speechKey: "global.spread",
        severity: "info",
        durationMs: 3000,
        dueMs: 100,
      },
    ]);
    expect(
      run.log(200, combatInput.cast(abilityId, boss, { id: "10FF0002", name: "Other" })).alerts,
    ).toEqual([]);
  },
);
