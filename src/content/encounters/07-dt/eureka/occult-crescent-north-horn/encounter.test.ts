import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-eureka-occult-crescent-north-horn");
if (registration === undefined) {
  throw new Error("Missing North Horn");
}
const north = registration;
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

it("tracks the local phantom level across an event exit", () => {
  const run = encounterDriver(north, "north-horn");
  run.next(combatInput.zone(1, 0, "542"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  run.log(100, "Director 21:80034E6C:80000014:039B:00:00:00");
  run.log(200, combatInput.gain("1106", player, player, "106"));
  expect(run.log(300, combatInput.gain("14D0", other, other, "1008")).sharedState).toEqual({
    criticalEncounter: "manyMouthsToFeed",
    phantomJob: { effectId: "1106", level: 6 },
  });
  run.log(400, "Director 21:80034E6C:80000014:00:00:00:00");
  expect(run.log(500, combatInput.gain("14D0", player, player, "1008")).sharedState).toEqual({
    criticalEncounter: null,
    phantomJob: { effectId: "14D0", level: 8 },
  });
  run.log(600, "Director 21:80034E6C:80000014:389:00:00:00");
  expect(run.session.sharedState?.criticalEncounter).toBe("twoHeadedAevis");
  expect(run.alerts).toEqual([]);
});
