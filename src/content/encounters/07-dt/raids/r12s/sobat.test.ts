import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const zone = combatInput.zone(1, 0, "52F");

const actionTowardNorth = (abilityId: string, family: "21" | "22", missing = false) => {
  const fields = combatInput.action(abilityId, boss).split("|");
  // The action record owns both snapshots; world positions must not replace its target-facing evidence.
  fields[0] = family;
  fields[30] = "100";
  fields[31] = missing ? "" : "90";
  fields[40] = "100";
  fields[41] = "100";
  return fields.join("|");
};

it.each([
  ["B521", "S"],
  ["B522", "E"],
  ["B523", "N"],
  ["B524", "W"],
] as const)("uses both recorded positions for %s", (ability, direction) => {
  for (const family of ["21", "22"] as const) {
    const { session: current } = runEncounter(registration.encounter, [
      zone,
      combatInput.log(2, 100, actionTowardNorth(ability, family)),
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: "getBehindDirection", values: { direction } },
    ]);
    expect(current.contentFailures).toEqual([]);
  }
});

it("keeps a general rear instruction when the action's target position is unavailable", () => {
  const { session: current } = runEncounter(registration.encounter, [
    zone,
    combatInput.log(2, 100, actionTowardNorth("B522", "22", true)),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "global.getBehind" }]);
});

it.each([
  [100, "getBehindDirection"],
  [2000, "global.getBehind"],
] as const)(
  "uses fresh heading evidence and degrades stale evidence at %sms",
  (castAt, messageKey) => {
    const { session: current } = runEncounter(registration.encounter, [
      zone,
      combatInput.log(2, 0, "271 10F:40000001:0:00:00:100:100:0"),
      combatInput.log(3, castAt, combatInput.cast("B527", boss)),
      combatInput.tick(4, castAt + 100),
    ]);
    expect(current.alerts).toMatchObject([{ messageKey }]);
    expect(current.contentFailures).toEqual([]);
  },
);

it.each([
  ["13", "finisherTankCleaves", "alert"],
  ["18", "finisherTankCleaves", "info"],
  ["19", "global.avoidTankCleave", "info"],
] as const)(
  "delivers Esoteric Finisher at cast completion for job %s",
  (job, messageKey, severity) => {
    const { frames, session: current } = runEncounter(registration.encounter, [
      zone,
      combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
      combatInput.log(
        3,
        1,
        `AddCombatant 03:10000001:Player:${job}:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0`,
      ),
      combatInput.log(4, 100, combatInput.cast("B525", boss)),
      combatInput.tick(5, 1599),
      combatInput.tick(6, 1600),
    ]);
    expect(frames[4]?.alerts).toEqual([]);
    expect(current.alerts).toMatchObject([{ messageKey, severity, dueMs: 1600 }]);
  },
);
