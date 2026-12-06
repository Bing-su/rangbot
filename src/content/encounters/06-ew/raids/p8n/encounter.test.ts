import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Hephaistos" };
const suneater = { id: "40000002", name: "Suneater" };
const torches = [
  { actorId: "40000002", x: 85, y: 85 },
  { actorId: "40000003", x: 95, y: 95 },
  { actorId: "40000004", x: 105, y: 105 },
];
const entry = registry.find(({ id }) => id === "ew-raid-p8n");
if (entry === undefined) {
  throw new Error("P8N is missing from the content registry");
}
const registration = entry;

function enter() {
  const driver = encounterDriver(registration, "p8n");
  driver.next({ kind: "zoneSnapshot", zoneId: "43F", elapsedMs: 0 });
  return driver;
}

function ventAdd(id: string) {
  return `AddCombatant 03:${id}:Suneater:00:90:0000:0::11404:1:100:100:0:0:0:0:0:0:0:0`;
}

function removeActor(id: string, name: string) {
  return `RemoveCombatant 04:${id}:${name}:00:90:0000:0::0:0:1:1:0:0:0:0:100:100:0:0`;
}

it("reuses the live pair on the next Vent wave and drops references on removal", () => {
  const driver = enter();
  driver.log(100, ventAdd("40000002"));
  driver.log(200, ventAdd("40000003"));
  const frame = driver.log(300, combatInput.cast("78F5", suneater));
  const request = driver.request(frame);
  expect(request).toMatchObject({ actorIds: ["40000002", "40000003"], notBeforeMs: 300 });
  expect(
    driver.reply(320, request, {
      kind: "positions",
      positions: [
        { actorId: "40000002", x: 115, y: 85, sampledAtMs: 310 },
        { actorId: "40000003", x: 85, y: 85, sampledAtMs: 310 },
      ],
    }).alerts,
  ).toMatchObject([{ messageKey: "direction.S", dueMs: 320 }]);
  driver.log(4000, combatInput.action("78F6", suneater));
  const nextWave = driver.log(4500, combatInput.cast("78F5", suneater));
  expect(driver.request(nextWave)).toMatchObject({ actorIds: ["40000002", "40000003"] });
  driver.log(5000, removeActor("40000002", suneater.name));
  driver.log(5100, removeActor("40000003", suneater.name));
  driver.log(5200, ventAdd("40000004"));
  const incomplete = driver.log(5500, combatInput.cast("78F5", { ...suneater, id: "40000004" }));
  expect(incomplete.positionRequests).toEqual([]);
  expect(incomplete.alerts).toEqual([]);
});

it("cancels an in-flight Vent lookup on the final hit reported as an area effect", () => {
  const driver = enter();
  const secondVent = "40000003";
  driver.log(100, ventAdd(suneater.id));
  driver.log(200, ventAdd(secondVent));
  const request = driver.request(driver.log(300, combatInput.cast("78F5", suneater)));
  driver.log(311, combatInput.action("78F6", suneater, { targetIndex: 1, targetCount: 2 }));
  expect(
    driver.reply(320, request, {
      kind: "positions",
      positions: [
        { actorId: suneater.id, x: 115, y: 85, sampledAtMs: 310 },
        { actorId: secondVent, x: 85, y: 85, sampledAtMs: 310 },
      ],
    }).alerts,
  ).toEqual([]);
  expect(driver.session.logRuleTasks).toEqual([]);
});

it.each([false, true])("discards a vent reply after removal, with reuse=%s", (reuse) => {
  const driver = enter();
  const secondVent = "40000003";
  driver.log(100, ventAdd(suneater.id));
  driver.log(200, ventAdd(secondVent));
  const request = driver.request(driver.log(300, combatInput.cast("78F5", suneater)));
  driver.log(311, removeActor(secondVent, suneater.name));
  if (reuse) {
    driver.log(315, ventAdd(secondVent));
  }
  expect(
    driver.reply(320, request, {
      kind: "positions",
      positions: [
        { actorId: suneater.id, x: 115, y: 85, sampledAtMs: 310 },
        { actorId: secondVent, x: 85, y: 85, sampledAtMs: 310 },
      ],
    }).alerts,
  ).toEqual([]);
});

it("waits for the torch batch and localizes the two open lanes", async () => {
  const driver = enter();
  driver.log(100, combatInput.cast("78F7", boss));
  for (const [index, { actorId }] of torches.entries()) {
    driver.log(1000 + index * 50, combatInput.cast("78F8", { ...boss, id: actorId }));
  }
  expect(driver.tick(1499).positionRequests).toEqual([]);
  const request = driver.request(driver.tick(1500));
  expect(request).toMatchObject({
    actorIds: ["40000002", "40000003", "40000004"],
    notBeforeMs: 100,
  });
  const { alerts } = driver.reply(1520, request, {
    kind: "positions",
    positions: torches.map(({ actorId, x, y }) => ({ actorId, x, y, sampledAtMs: 1499 })),
  });
  const values = { first: "outsideEast", second: "outsideSouth" };
  expect(alerts).toMatchObject([
    { messageKey: "torchPair", speechKey: "torchPair", dueMs: 1520, values },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "torchPair", { language: "en", values })).toMatchObject({
    text: "Outside East / Outside South",
  });
  expect(content.translate(i18n, "torchPair", { language: "ko", values })).toMatchObject({
    text: "동쪽 바깥 / 남쪽 바깥",
  });
});

function startTorchQuery() {
  const driver = enter();
  for (const { actorId } of torches) {
    driver.log(1000, combatInput.cast("78F8", { ...boss, id: actorId }));
  }
  const request = driver.request(driver.tick(1500));
  const originalSamples = {
    kind: "positions" as const,
    positions: torches.map(({ actorId, x, y }) => ({ actorId, x, y, sampledAtMs: 1505 })),
  };
  return { driver, request, originalSamples };
}

it("retries the larger Torch Flame batch within the original deadline", () => {
  const { driver, request, originalSamples } = startTorchQuery();
  const lateTorch = { actorId: "40000005", x: 115, y: 95 };
  driver.log(1510, combatInput.cast("78F8", { ...boss, id: lateTorch.actorId }));
  expect(driver.reply(1520, request, originalSamples).alerts).toEqual([]);

  const currentRequest = driver.request(driver.tick(1620));
  expect(currentRequest).toMatchObject({
    actorIds: ["40000002", "40000003", "40000004", "40000005"],
    expiresAtMs: 2000,
  });
  const positions = [...torches, lateTorch].map(({ actorId, x, y }) => ({
    actorId,
    x,
    y,
    sampledAtMs: 1630,
  }));
  expect(driver.reply(1640, currentRequest, { kind: "positions", positions }).alerts).toMatchObject(
    [{ messageKey: "lane.outsideSouth", dueMs: 1640 }],
  );
});

it("discards the Torch Flame reply when a batch member is removed", () => {
  const { driver, request, originalSamples } = startTorchQuery();
  driver.log(1510, "261 105:Remove:40000004");
  expect(driver.reply(1520, request, originalSamples).alerts).toEqual([]);
  expect(driver.tick(1620).positionRequests).toEqual([]);
});

it("cancels a pending Torch Flame position lookup when a new torch wave starts", () => {
  const driver = enter();
  driver.log(100, combatInput.cast("78F7", boss));
  driver.log(1000, combatInput.cast("78F8", boss));
  const request = driver.request(driver.tick(1500));
  driver.log(1510, combatInput.cast("71DE", boss));
  expect(
    driver.reply(1520, request, {
      kind: "positions",
      positions: [{ actorId: boss.id, x: 85, y: 85, sampledAtMs: 1500 }],
    }).alerts,
  ).toEqual([]);
});
