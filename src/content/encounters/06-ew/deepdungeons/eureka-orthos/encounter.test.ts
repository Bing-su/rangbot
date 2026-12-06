import { combatInput } from "$project/tests/helpers/combat-input";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { router } from "$src/engine/encounter-router";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const commonId = "ew-deep-dungeon-eureka-orthos";
const floorId = "ew-deep-dungeon-eureka-orthos-01-10";
const entries = registry.filter(({ id }) => id.startsWith(commonId));
const localPlayer = { id: "10000001", name: "Player" };
const otherPlayer = { id: "10000002", name: "Other" };

function enter(zoneId: string, job = 21) {
  const sourceId = "orthos";
  let state = router.create(
    entries.map(({ id, zoneIds, encounter }) => ({ id, zoneIds, encounter })),
    sourceId,
    { logLanguage: "ko" },
  );
  function send(input: Record<string, InputFixture>) {
    state = router.step(state, {
      ...input,
      sourceId,
      sequence: (state.session.sequence ?? 0) + 1,
    }).state;
    return state.session;
  }
  send({ kind: "zoneSnapshot", zoneId, elapsedMs: 0 });
  send({
    kind: "playerSnapshot",
    playerId: localPlayer.id,
    playerName: localPlayer.name,
    job,
    elapsedMs: 1,
  });
  return {
    log: (elapsedMs: number, body: string) =>
      send({ ...combatInput.log(0, elapsedMs, body), imported: false }),
  };
}

it("runs the shared and local floor rules together and removes the former floor's rules on exit", () => {
  const run = enter("44B");
  const boss = { id: "40000001", name: "간카나" };
  const pylon = "SystemLogMessage 29:80000001:1C4D:0:0:0";
  expect(run.log(100, pylon).alerts).toMatchObject([
    { contentId: commonId, messageKey: "pylonActive" },
  ]);
  expect(run.log(200, combatInput.cast("7AF7", boss)).alerts).toMatchObject([
    { contentId: floorId, messageKey: "global.aoe" },
  ]);
  run.log(300, "Territory 01:44C:Eureka Orthos");
  expect(run.log(400, combatInput.cast("7AF7", boss)).alerts).toEqual([]);
  expect(run.log(500, pylon).alerts).toMatchObject([
    { contentId: commonId, messageKey: "pylonActive" },
  ]);
  const sawtooth = { id: "40000002", name: "오르토스 톱날이빨" };
  expect(run.log(600, combatInput.cast("7E93", sawtooth)).alerts).toMatchObject([
    { contentId: "ew-deep-dungeon-eureka-orthos-11-20", messageKey: "global.goFront" },
  ]);
});

it("routes the 51–100 floor rules alongside the common triggers and replaces them on floor changes", () => {
  const run = enter("450");
  const sprite = { id: "40000001", name: "오르토스 얼음 정령" };
  const excalibur = { id: "40000002", name: "투신 엑스칼리버" };
  const pylon = "SystemLogMessage 29:80000001:1C4D:0:0:0";
  expect(run.log(100, combatInput.cast("7EF0", sprite)).alerts).toMatchObject([
    { contentId: "ew-deep-dungeon-eureka-orthos-51-60", messageKey: "global.getOut" },
  ]);
  run.log(200, "Territory 01:454:Eureka Orthos");
  expect(run.log(300, combatInput.cast("7EF0", sprite)).alerts).toEqual([]);
  expect(run.log(400, pylon).alerts).toMatchObject([
    { contentId: commonId, messageKey: "pylonActive" },
  ]);
  expect(run.log(500, combatInput.cast("7A60", excalibur)).alerts).toMatchObject([
    { contentId: "ew-deep-dungeon-eureka-orthos-91-100", messageKey: "global.getUnder" },
  ]);
});

it("suppresses repeated mimic spawns for one second", () => {
  const run = enter("454");
  const spawn = "AddCombatant 03:40000001:미믹:00:60:0000:0::2566:1:100:100:0:0:0:0:0:0:0:0";
  expect(run.log(100, spawn).alerts).toMatchObject([{ messageKey: "mimicSpawned", dueMs: 100 }]);
  expect(run.log(1099, spawn).alerts).toEqual([]);
  expect(run.log(1100, spawn).alerts).toMatchObject([{ messageKey: "mimicSpawned", dueMs: 1100 }]);
});

it.each([21, 24])("only advises interrupts on a job with silence capability (%i)", (job) => {
  const run = enter("44B", job);
  const mimic = { id: "40000001", name: "미믹" };
  const clone = { id: "40000002", name: "메라시디안 클론" };
  for (const [time, line, key] of [
    [100, combatInput.cast("801E", mimic), "interruptMimic"],
    [200, combatInput.cast("7FCB", clone), "interruptClone"],
  ] as const) {
    expect(run.log(time, line).alerts.map(({ messageKey }) => messageKey)).toEqual(
      job === 21 ? [key] : [],
    );
  }
});

it("calls Wild Horn knockback for the local target only", () => {
  const run = enter("44B");
  const source = { id: "40000001", name: "오르토스 베히모스" };
  expect(run.log(100, combatInput.cast("7E7C", source, otherPlayer)).alerts).toEqual([]);
  expect(run.log(200, combatInput.cast("7E7C", source, localPlayer)).alerts).toMatchObject([
    { contentId: floorId, messageKey: "global.knockback" },
  ]);
});

it.each([
  ["1C36", "14", "Lethargy duplicate", "슬로우가 중복"],
  ["1C36", "23", "Raising duplicate", "리레이즈 중복"],
  ["282F", "03", "Onion Knight duplicate", "양파 기사 중복"],
  ["282F", "04", "??? duplicate", "??? 중복"],
] as const)("translates duplicate message %s with param %s", async (id, param, en, ko) => {
  const run = enter("44B");
  const { alerts } = run.log(100, `SystemLogMessage 29:80000001:${id}:0:${param}:0`);
  const entry = entries.find(({ id: entryId }) => entryId === commonId);
  const alert = alerts[0];
  if (entry === undefined || alert === undefined) {
    throw new Error("Expected the shared rule to emit a duplicate-item alert");
  }
  expect(alerts).toMatchObject([{ contentId: commonId, severity: "info", dueMs: 100 }]);
  const i18n = await content.createI18n("en", entry.catalogs);
  for (const [language, text] of [
    ["en", en],
    ["ko", ko],
  ] as const) {
    for (const key of [alert.messageKey, alert.speechKey]) {
      expect(key).toBeDefined();
      expect(content.translate(i18n, key ?? "", { language, values: alert.values })).toMatchObject({
        text,
      });
    }
  }
});
