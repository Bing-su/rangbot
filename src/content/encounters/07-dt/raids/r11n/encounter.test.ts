import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-raid-r11n");
if (entry === undefined) {
  throw new Error("Missing R11N");
}
const registration = entry;
const boss = { id: "40000001", name: "The Tyrant" };

function driver() {
  const run = encounterDriver(registration, "r11n");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52C" });
  return run;
}

it.each(["The Tyrant", "더 타이런트"])(
  "recovers from the unique Domination Trophy action (%s) and retains later guidance",
  async (name) => {
    const run = driver();
    const source = { ...boss, name };
    expect(run.upcoming()).toEqual([]);
    run.log(1000, combatInput.action("B7BA", source));
    expect(
      run.upcoming().find((row) => row.id.endsWith("/dance-of-domination-x8-1534"))?.remainingMs,
    ).toBe(10700);
    expect(run.session.alerts).toEqual([]);
    run.log(1200, "263 107:40000002:B7B9:100:100:0:0");
    run.log(1300, "263 107:40000003:B7B9:100:100:0:1.5707963267948966");
    run.log(1400, "263 107:40000004:B7B9:100:100:0:-1.5707963267948966");
    run.log(1500, combatInput.cast("B7B9", source));
    expect(run.tick(1999).alerts).toEqual([]);
    const alert = run.tick(2000).alerts[0];
    expect(alert).toMatchObject({
      messageKey: "northSouth",
      speechKey: "northSouth",
      dueMs: 2000,
      durationMs: 3000,
    });
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, "northSouth", { language: "en" })).toMatchObject({
      text: "Go N/S Mid",
    });
    expect(content.translate(i18n, "northSouth", { language: "ko" })).toMatchObject({
      text: "남/북 중간으로",
    });
  },
);

it("does not select an occurrence from recurring Trophy Weapons or an unrelated source", () => {
  const run = driver();
  run.log(100, combatInput.action("B3CC", boss));
  run.log(200, combatInput.action("B7BA", { ...boss, name: "Other" }));
  expect(run.upcoming()).toEqual([]);
});

it("does not rewind a later recovered timeline on an old Domination Trophy action", () => {
  const run = driver();
  run.log(1000, combatInput.action("B3F3", boss));
  run.tick(1100);
  const before = run.upcoming();
  run.log(1100, combatInput.action("B7BA", boss));
  expect(run.upcoming()).toEqual(before);
});

it("recovers the clock without inventing missing Domination headings", () => {
  const run = driver();
  run.log(1000, combatInput.action("B7BA", boss));
  run.log(1500, combatInput.cast("B7B9", boss));
  expect(run.tick(2000).alerts).toMatchObject([{ messageKey: "unknownAvoid", dueMs: 2000 }]);
});

it.each(["The Tyrant", "더 타이런트"])(
  "recovers at Flatliner (%s) without replaying its earlier knockback warning",
  (name) => {
    const run = driver();
    const source = { ...boss, name };
    run.log(1000, combatInput.action("B3E8", source));
    expect(
      run.upcoming().find((row) => row.id.endsWith("/flatliner-split-3320"))?.remainingMs,
    ).toBe(2000);
    expect(run.session.alerts).toEqual([]);
    expect(run.log(4000, combatInput.cast("B3E9", source)).alerts).toMatchObject([
      { messageKey: "puddles", speechKey: "puddles", dueMs: 4000 },
    ]);
  },
);

it("follows the trophy tether chain in execution order even if links arrive out of order", async () => {
  const run = driver();
  run.log(100, combatInput.cast("B3CC", boss));
  run.log(110, "273 111:40000002:0197:11D2:0:0:0");
  run.log(120, "273 111:40000003:0197:11D3:0:0:0");
  run.log(130, "273 111:40000004:0197:11D1:0:0:0");
  run.log(140, "Tether 23:40000003:Weapon:40000004:Weapon:0000:0000:00F9:00000000:0000:0000");
  run.log(150, "Tether 23:40000001:The Tyrant:40000002:Weapon:0000:0000:00F9:00000000:0000:0000");
  run.log(160, "Tether 23:40000002:Weapon:40000003:Weapon:0000:0000:00F9:00000000:0000:0000");
  const frame = run.log(170, combatInput.cast("B3CD", boss));
  expect(frame.alerts).toMatchObject([
    {
      messageKey: "combo",
      durationMs: 15000,
      values: { first: "axe", second: "scythe", third: "sword" },
    },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  const alert = frame.alerts[0];
  if (alert === undefined || alert.speechKey === undefined) {
    throw new Error("Expected a spoken weapon order");
  }
  for (const [language, text] of [
    ["en", "Out => In => Intercards"],
    ["ko", "밖으로 => 안으로 => 대각선"],
  ] as const) {
    expect(content.translate(i18n, alert.messageKey, { language, values: alert.values }).text).toBe(
      text,
    );
    expect(content.translate(i18n, alert.speechKey, { language, values: alert.values }).text).toBe(
      text,
    );
  }
});

it("delays an Ultimate Trophy weapon announcement by 2.4 seconds", () => {
  const run = driver();
  run.log(100, combatInput.cast("B7EB", boss));
  run.log(200, "273 111:40000002:0197:11D1:0:0:0");
  expect(run.tick(2599).alerts).toEqual([]);
  expect(run.tick(2600).alerts).toMatchObject([{ messageKey: "next.sword", dueMs: 2600 }]);
});

it.each(["B7EB", "B7EC"])("recovers Ultimate Trophy advice from the %s action", async (id) => {
  const run = driver();
  expect(run.log(100, combatInput.action(id, boss)).alerts).toEqual([]);
  run.log(200, "273 111:40000002:0197:11D1:0:0:0");
  run.log(300, combatInput.action(id, boss));
  expect(run.tick(2599).alerts).toEqual([]);
  const [alert] = run.tick(2600).alerts;
  expect(alert).toMatchObject({
    messageKey: "next.sword",
    speechKey: "next.sword",
    dueMs: 2600,
    severity: "alert",
    durationMs: 3000,
  });
  const locale = await content.createI18n("en", registration.catalogs);
  expect(content.translate(locale, "next.sword", { language: "en" }).text).toBe("Intercards next");
  expect(content.translate(locale, "next.sword", { language: "ko" }).text).toBe("다음 대각선으로");
  expect(run.log(2700, combatInput.cast("B3CD", boss)).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("cancels a recovered Trophy warning on wipe and requires new phase evidence", () => {
  const run = driver();
  run.log(100, combatInput.action("B7EC", boss));
  run.log(200, "273 111:40000002:0197:11D1:0:0:0");
  run.log(300, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.tick(2600).alerts).toEqual([]);
  run.log(2700, "273 111:40000003:0197:11D2:0:0:0");
  expect(run.tick(5100).alerts).toEqual([]);
  expect(run.log(5200, combatInput.cast("B3CD", boss)).alerts).toMatchObject([
    { messageKey: "unknown", dueMs: 5200 },
  ]);
});

it("does not replay earlier weapon models when Trophy progress is recovered", () => {
  const run = driver();
  run.log(100, "273 111:40000002:0197:11D2:0:0:0");
  run.log(200, combatInput.action("B7EB", boss));
  expect(run.tick(2600).alerts).toEqual([]);
  expect(run.upcoming()).toEqual([]);
});

it("does not recover Trophy progress from an unrelated actor", () => {
  const run = driver();
  run.log(100, combatInput.action("B7EC", { id: "40000002", name: "Other" }));
  run.log(200, "273 111:40000003:0197:11D1:0:0:0");
  expect(run.tick(2600).alerts).toEqual([]);
  expect(run.log(2700, combatInput.cast("B3CD", boss)).alerts).toMatchObject([
    { messageKey: "unknown", dueMs: 2700 },
  ]);
});

it("corrects the repeating clock on the next center teleport", () => {
  const run = driver();
  run.log(1000, combatInput.action("B3F3", boss));
  run.tick(50000);
  const frame = run.log(160000, combatInput.action("B3B4", boss)).structured?.frame;
  expect(frame?.timelineError).toBeUndefined();
  expect(frame?.loops[0]?.iteration).toBe(0);

  expect(frame?.clocks.some(({ originMs }) => originMs === 49600)).toBe(true);
});

it("does not infer a weapon order from unrelated tethers", () => {
  const run = driver();
  for (const [index, source, target] of [
    [1, "40000002", "40000003"],
    [2, "40000003", "40000004"],
    [3, "40000004", "40000005"],
  ] as const) {
    run.log(
      index * 100,
      `Tether 23:${source}:Weapon:${target}:Weapon:0000:0000:00F9:00000000:0000:0000`,
    );
  }
  expect(run.log(400, combatInput.cast("B3CD", boss)).alerts).toMatchObject([
    { messageKey: "unknown", dueMs: 400 },
  ]);
});

it.each([
  {
    third: "40000004",
    key: "combo",
    values: { first: "axe", second: "unknown", third: "unknown" },
  },
  { third: "40000002", key: "unknown", values: undefined },
])("requires a non-cyclic weapon chain ending at $third", ({ third, key, values }) => {
  const run = driver();
  run.log(100, "273 111:40000002:0197:11D2:0:0:0");
  run.log(200, "Tether 23:40000001:The Tyrant:40000002:Weapon:0000:0000:00F9:00000000:0000:0000");
  run.log(300, "Tether 23:40000002:Weapon:40000003:Weapon:0000:0000:00F9:00000000:0000:0000");
  run.log(400, `Tether 23:40000003:Weapon:${third}:Weapon:0000:0000:00F9:00000000:0000:0000`);
  const [alert] = run.log(500, combatInput.cast("B3CD", boss)).alerts;
  expect(alert).toMatchObject({ messageKey: key, dueMs: 500, durationMs: 15000 });
  expect(alert?.values).toEqual(values);
  run.log(600, combatInput.cast("B3CC", boss));
  expect(run.log(700, combatInput.cast("B3CD", boss)).alerts).toMatchObject([
    { messageKey: "unknown", dueMs: 700 },
  ]);
});

it.each([
  {
    anchor: "B3DA",
    row: "one-and-only-castbar-2469",
    remainingMs: 10100,
    cast: "B3DC",
    dueMs: 7000,
    key: "global.aoe",
    english: "AoE",
    korean: "전체 공격",
  },
  {
    anchor: "B3F3",
    row: "arcadion-avalanche-platform-toss-4126",
    remainingMs: 9400,
    cast: "B3F4",
    dueMs: 6000,
    key: "south",
    english: "South",
    korean: "남쪽",
  },
])(
  "preserves the delayed follow-up after $anchor recovery",
  async ({ anchor, row, remainingMs, cast, dueMs, key, english, korean }) => {
    const run = driver();
    run.log(1000, combatInput.action(anchor, boss));
    expect(run.upcoming().find((event) => event.id.endsWith(`/${row}`))?.remainingMs).toBe(
      remainingMs,
    );
    run.log(2000, `StartsCasting 14:40000001:The Tyrant:${cast}:Action:E0000000::10.00:0:0:0:0`);
    expect(run.tick(dueMs - 1).alerts).toEqual([]);
    expect(run.tick(dueMs).alerts).toMatchObject([
      { messageKey: key, speechKey: key, dueMs, durationMs: 3000, severity: "info" },
    ]);
    const locale = await content.createI18n("en", registration.catalogs);
    expect(content.translate(locale, key, { language: "en" }).text).toBe(english);
    expect(content.translate(locale, key, { language: "ko" }).text).toBe(korean);
    run.log(
      dueMs + 100,
      `StartsCasting 14:40000001:The Tyrant:${cast}:Action:E0000000::10.00:0:0:0:0`,
    );
    run.log(dueMs + 200, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.tick(dueMs + 10000).alerts).toEqual([]);
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);
