import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r7s");
if (registration === undefined) {
  throw new Error("Missing r7s");
}
const entry = registration;
const player = { id: "10FF0001", name: "Player" };
function driver(job = 24) {
  const run = encounterDriver(entry, "r7s");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4ED" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

const boss = { id: "40000001", name: "Brute Abombinator" };
const cast = (id: string) => combatInput.cast(id, boss);

it.each([
  [19, "smashTank", "In"],
  [24, "smashParty", "Out"],
])("uses stored Stoneringer and job %i for Smash", (job, messageKey, move) => {
  const run = driver(job);
  expect(run.log(100, cast("A55D")).alerts).toMatchObject([
    { messageKey: "moveOut", durationMs: 11500 },
  ]);
  expect(run.log(200, cast("A55F")).alerts).toMatchObject([
    { messageKey, values: { stone: "Out", move }, durationMs: 3500 },
  ]);
  expect(run.log(300, cast("A55F")).alerts).toMatchObject([
    { messageKey, values: { stone: "Unknown", move } },
  ]);
});

it("consumes the paired weapons and changes the follow-up after the first pair", () => {
  const run = driver();
  run.log(100, cast("A5A0"));
  expect(run.log(200, cast("A5A3")).alerts).toMatchObject([
    { messageKey: "wallOut.raidwide.right" },
  ]);
  expect(run.log(300, cast("A5A5")).alerts).toMatchObject([{ messageKey: "wallIn.spread" }]);
  run.log(400, cast("A5A1"));
  expect(run.log(500, cast("A5A5")).alerts).toMatchObject([{ messageKey: "wallIn.lariat.right" }]);
  expect(run.log(600, cast("A5A3")).alerts).toMatchObject([{ messageKey: "wallOut" }]);
});

it("restores the next Brutal Impact count on the recovery observation", () => {
  const run = driver();
  run.log(100, combatInput.action("A57C", boss));
  expect(run.log(200, cast("A55B")).alerts).toMatchObject([
    { messageKey: "brutal", values: { count: 7 } },
  ]);
});
