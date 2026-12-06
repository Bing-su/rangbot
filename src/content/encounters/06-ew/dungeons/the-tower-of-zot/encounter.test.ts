import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Minduruva" };

function setup(sealArena = true) {
  const entry = registry.find(({ id }) => id === "ew-dungeon-the-tower-of-zot");
  if (entry === undefined) {
    throw new Error("Zot is missing from the content registry");
  }
  const driver = encounterDriver(entry, "zot");
  driver.next({ kind: "zoneSnapshot", zoneId: "3B8", elapsedMs: 0 });
  if (sealArena) {
    driver.log(1000, "SystemLogMessage 29:80000001:7DC:0:E95:F");
  }
  return { driver, catalogs: entry.catalogs };
}

it.each([
  ["629A", "6292", "fireOrb", "Under Orb 2", "2번 구슬 밑으로"],
  ["631D", "6293", "bioOrb", "Behind Orb 2", "2번 구슬 뒤로"],
  ["631D", "6291", "fireThenBio", "Get Under => Behind Orb 2", "보스 아래로 => 2번 구슬 뒤로"],
  ["629A", "6294", "bioThenFire", "Get Behind => Under Orb 2", "보스 뒤로 => 2번 구슬 밑으로"],
] as const)(
  "counts an earlier transmute before %s and translates the %s call",
  async (transmute, cast, key, en, ko) => {
    const { driver, catalogs } = setup();
    driver.log(2000, combatInput.cast("631B", boss));
    driver.log(3000, combatInput.cast(transmute, boss));
    const { alerts } = driver.log(4000, combatInput.cast(cast, boss));
    expect(alerts).toMatchObject([
      { messageKey: key, speechKey: key, dueMs: 4000, durationMs: 12000, values: { num: 2 } },
    ]);
    const i18n = await content.createI18n("en", catalogs);
    expect(content.translate(i18n, key, { language: "en", values: { num: 2 } })).toMatchObject({
      text: en,
    });
    expect(content.translate(i18n, key, { language: "ko", values: { num: 2 } })).toMatchObject({
      text: ko,
    });
  },
);

it("clears orb state on Dhrupad and on arena release", () => {
  const { driver } = setup();
  driver.log(2000, combatInput.cast("631D", boss));
  driver.log(3000, combatInput.cast("629C", boss));
  expect(driver.log(4000, combatInput.cast("6292", boss)).alerts).toEqual([]);
  driver.log(5000, combatInput.cast("629A", boss));
  expect(driver.log(6000, combatInput.cast("6292", boss)).alerts).toMatchObject([
    { messageKey: "fireOrb", values: { num: 1 } },
  ]);
  driver.log(7000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  driver.log(8000, "SystemLogMessage 29:80000001:7DC:0:E95:F");
  expect(driver.log(9000, combatInput.cast("6294", boss)).alerts).toMatchObject([
    { messageKey: "global.getBehind" },
  ]);
});

it("starts the Sisters' timeline at Cinduruva's opening ability when the seal was missed", () => {
  const { driver } = setup(false);
  const sameArena = driver.log(2000, combatInput.action("62A6", { ...boss, name: "Sanduruva" }));
  expect(sameArena.structured?.frame.running).toBe(false);
  const recovered = driver.log(3000, combatInput.action("62BA", { ...boss, name: "Cinduruva" }));
  expect(recovered.structured?.frame.phaseId).toBe("magus-sisters/opening");
  expect(driver.upcoming()).toContainEqual(
    expect.objectContaining({ id: "magus-sisters/opening/samsara-20098", remainingMs: 7300 }),
  );
});
