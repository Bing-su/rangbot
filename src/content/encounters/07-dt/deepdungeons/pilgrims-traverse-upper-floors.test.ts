import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function driver(floor: "71-80" | "81-90" | "91-100", zone: string) {
  const id = "dt-deep-dungeon-pilgrims-traverse-" + floor;
  const registration = registry.find((entry) => entry.id === id);
  if (registration === undefined) {
    throw new Error("Missing Pilgrim's Traverse " + floor);
  }
  const run = encounterDriver(registration, id, "ko");
  run.next(combatInput.zone(1, 0, zone));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  return run;
}

it.each([
  ["A9C9", "ring", "front", "back"],
  ["A9CB", "ring", "back", "front"],
  ["A9CD", "lair", "front", "back"],
  ["A9CF", "lair", "back", "front"],
])(
  "inverts %s only for the player's next cleave under Shadow of Death",
  (ability, key, inverted, normal) => {
    const run = driver("71-80", "508");
    const boss = { id: "40000001", name: "면죄된 모독" };
    const cast = combatInput.cast(ability, boss);
    run.log(100, combatInput.gain("11A6", boss, player));
    expect(run.log(200, cast).alerts).toMatchObject([
      { messageKey: key, values: { side: inverted } },
    ]);
    run.log(300, combatInput.gain("11A6", boss, other));
    expect(run.log(400, cast).alerts).toMatchObject([
      { messageKey: key, values: { side: normal } },
    ]);
  },
);

it("warns the Pyretic target before the cast and uses the observed effect countdown", () => {
  const run = driver("81-90", "509");
  const succubus = { id: "40000001", name: "부름받은 서큐버스" };
  expect(run.log(100, combatInput.cast("A93A", succubus, player)).alerts).toMatchObject([
    { messageKey: "heatOnYou", severity: "alarm", dueMs: 100 },
  ]);
  expect(run.log(200, combatInput.gain("3C0", succubus, other, "00", 3)).alerts).toEqual([]);
  expect(run.log(300, combatInput.gain("3C0", succubus, player, "00", 3)).alerts).toMatchObject([
    {
      messageKey: "stopEverything",
      severity: "alarm",
      dueMs: 300,
      durationMs: 3000,
      countdownMs: 3000,
    },
  ]);
});

it("requests line of sight only for the player targeted by Arachne Web", () => {
  const run = driver("91-100", "50A");
  const bachelor = { id: "40000001", name: "부름받은 총각거미" };
  expect(run.log(100, combatInput.cast("AD41", bachelor, other)).alerts).toEqual([]);
  expect(run.log(200, combatInput.cast("AD41", bachelor, player)).alerts).toMatchObject([
    { messageKey: "global.breakLineOfSight", values: { target: bachelor.name }, dueMs: 200 },
  ]);
});
