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
