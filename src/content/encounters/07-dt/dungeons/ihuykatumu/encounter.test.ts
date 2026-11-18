import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-ihuykatumu");
if (entry === undefined) {
  throw new Error("Missing Ihuykatumu registration");
}
const registration = entry;

it.each([
  ["132A", "punutiy", "hydrowave-10163", 1300],
  ["132B", "drowsie", "sow-20252", 10200],
  ["132C", "apollyon", "blade-30190", 4000],
])("recovers arena %s at its seal and closes on unseal", (seal, boss, event, remainingMs) => {
  const run = encounterDriver(registration, "ihuykatumu");
  run.next(combatInput.zone(1, 0, "48F"));
  const recovered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(recovered.structured?.frame.phaseId).toBe(boss + "/arena");
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + event))?.remainingMs).toBe(remainingMs);
  run.log(17000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it.each([
  ["en", "Apollyon", "Avoid Whirlwind star lines"],
  ["ko", "아폴리온", "회오리의 8방향 장판 피하기"],
])("keeps all three Windwhistle call times for %s logs", async (language, name, expected) => {
  const run = encounterDriver(registration, "ihuykatumu", language);
  run.next(combatInput.zone(1, 0, "48F"));
  run.log(1000, "SystemLogMessage 29:80000001:7DC:0:132C:F");
  run.log(2000, combatInput.action("8E07", { id: "40000001", name }));
  expect(run.tick(8999).alerts).toEqual([]);
  run.tick(9000);
  run.tick(17000);
  run.tick(25000);
  expect(run.alerts).toMatchObject(
    [9000, 17000, 25000].map((dueMs) => ({
      dueMs,
      messageKey: "avoidWhirlwindLines",
      severity: "info",
    })),
  );
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "avoidWhirlwindLines")).toMatchObject({ text: expected });
});

it("warns for the personal marker and suppresses duplicate ivy casts independently", () => {
  const run = encounterDriver(registration, "ihuykatumu");
  run.next(combatInput.zone(1, 0, "48F"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: "10000001",
    playerName: "Player",
    job: 19,
  });
  expect(
    run.log(1000, "TargetIcon 1B:10000002:Other:0000:0000:008B:0000:0000:0000").alerts,
  ).toEqual([]);
  expect(
    run.log(1001, "TargetIcon 1B:10000001:Player:0000:0000:008B:0000:0000:0000").alerts,
  ).toMatchObject([{ messageKey: "moveAway", dueMs: 1001, severity: "info" }]);
  const ivy = { id: "40000001", name: "Ihuykatumu Ivy" };
  run.log(2000, combatInput.cast("8E7F", ivy));
  run.log(2001, combatInput.cast("8E7F", { ...ivy, id: "40000002" }));
  run.log(2002, combatInput.cast("8E82", ivy));
  expect(run.tick(3999).alerts).toEqual([]);
  expect(run.tick(4000).alerts).toMatchObject([{ messageKey: "avoidSmallIvy", dueMs: 4000 }]);
  expect(run.tick(4001).alerts).toEqual([]);
  expect(run.tick(4002).alerts).toMatchObject([{ messageKey: "avoidLargeIvy", dueMs: 4002 }]);
});
