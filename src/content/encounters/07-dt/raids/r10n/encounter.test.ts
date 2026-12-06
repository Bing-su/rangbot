import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-raid-r10n");
if (entry === undefined) {
  throw new Error("Missing R10N");
}
const registration = entry;
const red = { id: "40000001", name: "Red Hot" };

function driver(logLanguage = "en") {
  const run = encounterDriver(registration, "r10n", logLanguage);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52A" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: "10000001",
    playerName: "Player",
    job: 24,
  });
  return run;
}

it.each([
  ["en", "Red Hot", "Bait Fire cone from S"],
  ["ko", "레드 핫", "남에서 오는 불 부채꼴 유도"],
])("recovers both forecast and Snaking advice in %s", async (language, name, text) => {
  const run = driver(language);
  run.log(1000, combatInput.action("B5A1", { ...red, name }));
  expect(run.upcoming().find((row) => row.id.endsWith("/untargetable-49"))?.remainingMs).toBe(800);
  const [alert] = run.log(
    1200,
    "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000",
  ).alerts;
  expect(alert).toMatchObject({
    messageKey: "snake",
    speechKey: "snake",
    severity: "info",
    dueMs: 1200,
    durationMs: 3000,
    values: { element: "fire", dir: "S" },
  });
  const locale = await content.createI18n(language, registration.catalogs);
  expect(content.translate(locale, "snake", { values: alert?.values }).text).toBe(text);
  run.log(1300, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.upcoming()).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["absent", "", false],
  ["blank", ":", false],
  ["zero", ":0000:0000:0000", false],
  ["another player", ":10000002:0000:0000", false],
  ["local player", ":10000001:0000:0000", true],
  ["padded local player", ":0010000001:0000:0000", true],
] as const)(
  "only calls Cutback Blaze for the local player when data0 is %s",
  (_, suffix, expected) => {
    const run = driver();
    const marker = "TargetIcon 1B:40000001:Red Hot:0000:0000:0298";
    const { alerts } = run.log(100, marker + suffix);
    expect(alerts.map(({ messageKey, dueMs }) => ({ messageKey, dueMs }))).toEqual(
      expected ? [{ messageKey: "coneSpread", dueMs: 100 }] : [],
    );
  },
);

it("uses the payload even when the marker target is the local player", () => {
  const run = driver();
  expect(
    run.log(100, "TargetIcon 1B:10000001:Player:0000:0000:0298:10000002:0000:0000").alerts,
  ).toEqual([]);
});

it("delivers Xtreme Spectacular at cast completion", () => {
  const run = driver();
  run.log(100, combatInput.cast("B5A1", red));
  expect(run.tick(1599).alerts).toEqual([]);
  expect(run.tick(1600).alerts).toMatchObject([{ messageKey: "spectacular", dueMs: 1600 }]);
});

it.each([
  ["0296", "fire", "06", ["S", "SW", "W", "middle"]],
  ["0295", "water", "08", ["N", "NE", "E", "middle"]],
  ["0296", "fire", "08", ["S", "SW", "W", "NW"]],
  ["0295", "water", "06", ["N", "NE", "E", "SE"]],
] as const)(
  "counts each %s wave once with the observed %s/%s pattern",
  (marker, element, location, directions) => {
    const run = driver();
    run.log(0, combatInput.action("B5A1", red));
    run.log(100, `257 101:80000000:00020001:${location}:00:0000`);
    for (const [index, dir] of directions.entries()) {
      const at = 200 + index * 3100;
      run.log(at, `TargetIcon 1B:10000002:Other:0000:0000:${marker}:0000:0000:0000`);
      expect(
        run.log(at + 10, `TargetIcon 1B:10000001:Player:0000:0000:${marker}:0000:0000:0000`).alerts,
      ).toMatchObject([{ messageKey: "snake", values: { element, dir } }]);
      run.log(at + 20, combatInput.action("B5A1", red));
    }
    expect(
      run.log(13000, `TargetIcon 1B:10000001:Player:0000:0000:${marker}:0000:0000:0000`).alerts,
    ).toMatchObject([{ messageKey: "snake", values: { dir: "unknown" } }]);
  },
);

it("can count from an observed pull without requiring the Spectacular anchor", () => {
  const run = driver();
  run.log(0, "260 104:1:0:1:1");
  run.log(10, "260 104:1:1:1:1");
  expect(
    run.log(100, "TargetIcon 1B:10000001:Player:0000:0000:0295:0000:0000:0000").alerts,
  ).toMatchObject([{ messageKey: "snake", values: { element: "water", dir: "N" } }]);
});

it.each([
  ["en", "Bait Fire cone from ???"],
  ["ko", "???에서 오는 불 부채꼴 유도"],
])(
  "keeps immediate personal bait advice with explicit uncertainty in %s",
  async (language, text) => {
    const run = driver();
    const alerts = run.log(
      100,
      "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000",
    ).alerts;
    expect(alerts).toMatchObject([
      { messageKey: "snake", speechKey: "snake", dueMs: 100, durationMs: 3000, severity: "info" },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "snake", { language, values: alerts[0]?.values })).toMatchObject(
      { text },
    );
  },
);

it("keeps cut-start rounds unknown even after an old phase action arrives", () => {
  const run = driver();
  const marker = "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000";
  expect(run.log(100, marker).alerts).toMatchObject([
    { messageKey: "snake", values: { element: "fire", dir: "unknown" }, dueMs: 100 },
  ]);
  run.log(200, combatInput.action("B5A1", red));
  expect(run.log(3200, marker).alerts).toMatchObject([
    { messageKey: "snake", values: { dir: "unknown" } },
  ]);
});

it("resets observed Snaking progress on wipe", () => {
  const run = driver();
  const marker = "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000";
  run.log(0, combatInput.action("B5A1", red));
  run.log(100, marker);
  run.log(200, "Director 21:80034E6C:4000000F:52A:00:00:00");
  expect(run.log(300, marker).alerts).toMatchObject([
    { messageKey: "snake", values: { dir: "unknown" } },
  ]);
  run.log(400, "Director 21:80034E6C:4000000F:52A:00:00:00");
  run.log(500, combatInput.action("B5A1", red));
  expect(run.log(600, marker).alerts).toMatchObject([
    { messageKey: "snake", values: { dir: "S" } },
  ]);
});

it.each(["0296", "0295"])(
  "does not guess the fourth wave's center assignment without its map effect (%s)",
  (marker) => {
    const run = driver();
    run.log(0, combatInput.action("B5A1", red));
    for (const atMs of [100, 3200, 6300]) {
      run.log(atMs, `TargetIcon 1B:10000002:Other:0000:0000:${marker}:0000:0000:0000`);
    }
    expect(
      run.log(9400, `TargetIcon 1B:10000001:Player:0000:0000:${marker}:0000:0000:0000`).alerts,
    ).toMatchObject([{ messageKey: "snake", values: { dir: "unknown" } }]);
  },
);

it.each([422500, 424100])("resynchronizes the second cycle at %d ms", (at) => {
  const run = driver();
  run.log(1000, combatInput.action("B5A1", red));
  const cast = run.log(at, combatInput.cast("B582", red));
  expect(cast.structured?.frame.timelineError).toBeUndefined();
  expect(cast.structured?.frame.loops[0]?.iteration).toBe(1);
  expect(cast.structured?.frame.clocks.some(({ originMs }) => originMs === at - 2600)).toBe(true);
  const impact = run.log(at + 4700, combatInput.action("B582", red));
  expect(impact.structured?.frame.timelineError).toBeUndefined();
  expect(impact.structured?.frame.running).toBe(true);
});

it.each(["271 10F:40000010:0:00:00:120:100:0", "261 105:Change:40000010:PosX:120:PosY:100:PosZ:0"])(
  "uses complete wave coordinates and drops them for the next unknown tether: %s",
  (position) => {
    const run = driver();
    run.log(100, position);
    run.log(200, "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000");
    run.tick(300);
    expect(run.log(400, "263 107:40000002:B593:100:90:0:0").alerts).toMatchObject([
      { messageKey: "swell", values: { wave: "E", avoid: "N" } },
    ]);
    run.log(500, "Tether 23:40000002:Deep Blue:40000011:Wave:0000:0000:0174:00000000:0000:0000");
    run.tick(600);
    expect(run.log(700, "263 107:40000002:B593:100:90:0:0").alerts).toMatchObject([
      { messageKey: "swellUnknown" },
    ]);
  },
);

it("does not recover at an ambiguous Sick Swell occurrence", () => {
  const run = driver();
  const frame = run.log(1000, combatInput.action("B590", { id: "40000002", name: "Deep Blue" }));
  expect(frame.structured?.frame.running).toBe(false);
});

it.each([
  "271 10F:40000010:0:00:00:120:100:0",
  "AddCombatant 03:40000010:Wave:0:64:0000:0::0:0:1:1:0:0:0:0:120:100:0:0",
])("accepts the first wave placement arriving during the source's 100 ms delay: %s", (position) => {
  const run = driver();
  run.log(100, "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000");
  run.log(150, position);
  run.tick(200);
  expect(run.log(300, "263 107:40000002:B593:100:90:0:0").alerts).toMatchObject([
    { messageKey: "swell", dueMs: 300, values: { wave: "E", avoid: "N" } },
  ]);
  expect(run.failures).toEqual([]);
});

it("does not retain a pending wave observation across wipe", () => {
  const run = driver();
  run.log(100, "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000");
  run.log(150, "Director 21:80000000:4000000F:00:00:00:00");
  run.log(180, "271 10F:40000010:0:00:00:120:100:0");
  run.tick(200);
  expect(run.log(300, "263 107:40000002:B593:100:90:0:0").alerts).toMatchObject([
    { messageKey: "swellUnknown", dueMs: 300 },
  ]);
});

it.each([
  ["017D", "baitFire"],
  ["017C", "baitWater"],
])("identifies the personal %s tether by its source actor", (id, key) => {
  const run = driver();
  expect(
    run.log(100, `Tether 23:10000001:Player:40000001:Boss:0000:0000:${id}:00000000:0000:0000`)
      .alerts,
  ).toMatchObject([{ messageKey: key, dueMs: 100, severity: "info" }]);
  expect(
    run.log(200, `Tether 23:10000002:Player:10000001:Player:0000:0000:${id}:00000000:0000:0000`)
      .alerts,
  ).toEqual([]);
});
