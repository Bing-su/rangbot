import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "The Endsinger" };
const star = { id: "40000002", name: "Doomed Stars" };
const entry = registry.find(({ id }) => id === "ew-trial-endsinger");
if (entry === undefined) {
  throw new Error("The Endsinger is missing from the content registry");
}
const registration = entry;

function setup() {
  const driver = encounterDriver(registration, "endsinger");
  driver.next({ kind: "zoneSnapshot", zoneId: "3E5", elapsedMs: 0 });
  return driver;
}

function tetherToStar() {
  return `Tether 23:${boss.id}:${boss.name}:${star.id}:${star.name}:0000:0000:00A6:00000000:0000:0000`;
}

it("queries the original star after 500 ms and keeps its direction for a later Fatalism", async () => {
  const driver = setup();
  driver.log(100, combatInput.cast("662E", star));
  expect(driver.tick(599).positionRequests).toEqual([]);
  const request = driver.request(driver.tick(600));
  expect(request).toMatchObject({ actorIds: [star.id] });
  driver.reply(650, request, {
    kind: "positions",
    positions: [{ actorId: star.id, x: 90, y: 90, sampledAtMs: 640 }],
  });
  driver.log(20000, tetherToStar());
  driver.tick(29999);
  expect(driver.alerts).toHaveLength(1);
  driver.tick(30000);

  expect(driver.failures).toEqual([]);
  expect(driver.alerts.map(({ messageKey, dueMs }) => [messageKey, dueMs])).toEqual([
    ["global.direction.SE", 650],
    ["global.direction.SE", 30000],
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  const alert = driver.alerts[0];
  expect(content.translate(i18n, alert?.messageKey ?? "", { language: "en" }).text).toBe(
    "Southeast",
  );
  expect(content.translate(i18n, alert?.speechKey ?? "", { language: "ko" }).text).toBe("남동쪽");
});

it("drops a pending Interstellar when the encounter reaches Planetes", () => {
  const driver = setup();
  driver.log(100, combatInput.cast("662C", boss));
  driver.log(1000, combatInput.nameToggle(boss, "00"));
  driver.log(2000, combatInput.cast("6B58", boss));
  expect(driver.tick(5000).positionRequests).toEqual([]);
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual(["global.aoe"]);
});
