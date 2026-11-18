import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-deep-dungeon-pilgrims-traverse-11-20");
if (entry === undefined) {
  throw new Error("Missing Pilgrim's Traverse Stones 11–20");
}
const registration = entry;
const boss = { id: "40000001", name: "면죄된 모방" };
const foot = (count: string) => combatInput.gain("808", boss, boss, count);

it("reads first and last distinct foot telegraphs in Korean and clears them on landing", () => {
  const run = encounterDriver(registration, "forgiven-emulation", "ko");
  run.next(combatInput.zone(1, 0, "502"));
  expect([
    run.log(100, foot("395")).alerts,
    run.log(101, foot("395")).alerts,
    run.log(200, foot("398")).alerts,
    run.log(250, foot("399")).alerts,
    run.log(300, foot("397")).alerts,
    run.log(400, foot("396")).alerts,
  ]).toMatchObject([
    [],
    [],
    [],
    [],
    [],
    [{ messageKey: "touchdown", values: { first: "NE", last: "NW" }, dueMs: 400 }],
  ]);
  run.log(500, combatInput.action("A9BF", boss));
  expect([
    run.log(600, foot("396")).alerts,
    run.log(700, foot("397")).alerts,
    run.log(800, foot("398")).alerts,
    run.log(900, foot("395")).alerts,
  ]).toMatchObject([
    [],
    [],
    [],
    [{ messageKey: "touchdown", values: { first: "NW", last: "NE" }, dueMs: 900 }],
  ]);
});
