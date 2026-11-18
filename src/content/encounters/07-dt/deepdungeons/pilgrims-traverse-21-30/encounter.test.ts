import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-deep-dungeon-pilgrims-traverse-21-30");
if (entry === undefined) {
  throw new Error("Missing Pilgrim's Traverse Stones 21–30");
}
const registration = entry;
const boss = { id: "40000001", name: "면죄된 배반" };

function driver() {
  const run = encounterDriver(registration, "forgiven-treachery", "ko");
  run.next(combatInput.zone(1, 0, "503"));
  return run;
}

it.each([
  ["9ADA", "middleOrOuter"],
  ["9ADB", "innerOrOuter"],
  ["9AFA", "innerOrMiddle"],
  ["9B3F", "innerOrMiddle"],
])("warns four seconds before Brutal Halo %s", (ability, safe) => {
  const run = driver();
  run.log(100, combatInput.cast(ability, boss).replace(":1.50:", ":8.00:"));
  expect(run.tick(4099).alerts).toEqual([]);
  expect(run.tick(4100).alerts).toMatchObject([
    { messageKey: safe, dueMs: 4100, durationMs: 4000, countdownMs: 4000 },
  ]);
});

it.each([
  ["9E67", "global.goLeft", "rightBehindHand"],
  ["AF7F", "global.goRight", "leftBehindHand"],
])("changes sides on the observed Grip of Salvation hit %s", (ability, first, next) => {
  const run = driver();
  expect(run.log(100, combatInput.cast(ability, boss)).alerts).toMatchObject([
    { messageKey: first, dueMs: 100, durationMs: 1500 },
  ]);
  const hit = run.log(1500, combatInput.action(ability, boss));
  expect(hit).toMatchObject({
    contentFailures: [],
    alerts: [{ messageKey: next, dueMs: 1500, durationMs: 8000 }],
  });
});
