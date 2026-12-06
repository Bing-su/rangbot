import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Hippokampos" };
const hippo = { actorId: "40000002", bnpcId: 13721, x: 100, y: 100 };
const entry = registry.find(({ id }) => id === "ew-raid-p2n");
if (entry === undefined) {
  throw new Error("P2N is missing from the content registry");
}
const registration = entry;

function enter() {
  const driver = encounterDriver(registration, "p2n");
  driver.next({ kind: "zoneSnapshot", zoneId: "3EC", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  return driver;
}

it.each([
  ["67F8", Math.PI, "corners.N", "North Corners", "북쪽 모서리"],
  ["67F8", Math.PI / 2, "corners.E", "East Corners", "동쪽 모서리"],
  ["67F8", 0, "corners.S", "South Corners", "남쪽 모서리"],
  ["67F8", -Math.PI / 2, "corners.W", "West Corners", "서쪽 모서리"],
  ["67F7", Math.PI, "direction.W", "West", "서쪽"],
  ["67F9", Math.PI, "direction.E", "East", "동쪽"],
] as const)("uses a fresh body heading for Cataract %s at %f", async (id, heading, key, en, ko) => {
  const driver = enter();
  driver.log(100, combatInput.cast(id, boss));
  expect(driver.tick(1099).positionRequests).toEqual([]);
  const request = driver.request(driver.tick(1100));
  expect(request).toMatchObject({ bnpcId: 13721, notBeforeMs: 1100, required: ["heading"] });
  const frame = driver.reply(1120, request, {
    kind: "positions",
    positions: [{ ...hippo, heading, sampledAtMs: 1100 }],
  });
  expect(frame.alerts).toMatchObject([{ messageKey: key, speechKey: key, dueMs: 1120 }]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, key, { language: "en" })).toMatchObject({ text: en });
  expect(content.translate(i18n, key, { language: "ko" })).toMatchObject({ text: ko });
});

it("keeps quiet if Cataract's current boss cannot be uniquely identified", () => {
  const driver = enter();
  driver.log(100, combatInput.cast("67F7", boss));
  const request = driver.request(driver.tick(1100));
  const sample = { ...hippo, heading: 0, sampledAtMs: 1100 };
  const frame = driver.reply(1120, request, {
    kind: "positions",
    positions: [sample, { ...sample, actorId: "40000003" }],
  });
  expect(frame.alerts).toEqual([]);
  expect(frame.ruleTrace).toContainEqual(
    expect.objectContaining({ stage: "resolve", reason: "insufficientEvidence" }),
  );
});

it.each([
  ["99", ["direction.E"]],
  ["101", ["direction.W"]],
  ["", []],
] as const)("uses Dissociation's cast position %s", (x, expected) => {
  const driver = enter();
  const cast = `20|2026-11-27T00:00:00.0000000+00:00|40000001|Hippokampos|6806|Dissociation|E0000000||5.000|${x}|100|0|0|0123456789abcdef`;
  expect(driver.log(100, cast).alerts.map(({ messageKey }) => messageKey)).toEqual(expected);
});

it("calls Predatory Sight three seconds after the cast and never after a wipe", () => {
  const driver = enter();
  driver.log(100, combatInput.cast("680A", boss));
  expect(driver.tick(3099).alerts).toEqual([]);
  expect(driver.tick(3100).alerts).toMatchObject([
    { messageKey: "global.doritoStack", dueMs: 3100 },
  ]);
  driver.log(4000, combatInput.cast("680A", boss));
  driver.log(5000, "Director 21:80000000:4000000F:00:00:00:00");
  expect(driver.tick(7000).alerts).toEqual([]);
});

function coherenceStack(targetIndex: number) {
  return combatInput.action("6D14", boss, {
    target: { id: "10000002", name: "Other Player" },
    targetIndex,
    targetCount: 2,
  });
}

it("consumes a personal flare once across the target lines of its Coherence stack", () => {
  const driver = enter();
  expect(
    driver.log(100, "TargetIcon 1B:10000001:Player:0000:0000:0057:0000:0000:0000").alerts,
  ).toMatchObject([{ messageKey: "flareOnYou" }]);
  expect(driver.log(200, coherenceStack(0)).alerts).toEqual([]);
  expect(driver.log(201, coherenceStack(1)).alerts).toEqual([]);
  expect(driver.log(300, coherenceStack(0)).alerts).toMatchObject([
    { messageKey: "lineStackOn", values: { player: "Other Player" } },
  ]);
});
