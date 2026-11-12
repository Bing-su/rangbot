import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r3n");
if (registration === undefined) {
  throw new Error("Missing R3N registration");
}
const { encounter } = registration;
function cast(id: string, name = "Brute Bomber", target = { id: "E0000000", name: "" }) {
  return runEncounter(encounter, [
    combatInput.zone(1, 0, "4CD"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(3, 100, combatInput.cast(id, { id: "40000001", name }, target)),
  ]).current;
}
it.each([
  ["93D6", "global.aoe", "info", 3000],
  ["9AD4", "east", "alert", 3000],
  ["9AD5", "west", "alert", 3000],
  ["93B5", "global.getBehind", "alert", 3000],
  ["93B2", "towers", "info", 3000],
  ["93D0", "clockwise", "info", 3000],
  ["9B42", "clockwise", "info", 3000],
  ["93D1", "counterclockwise", "info", 3000],
  ["9B43", "counterclockwise", "info", 3000],
  ["93B6", "fuses", "info", 3000],
  ["9ADC", "eastWest", "info", 15000],
  ["9ADD", "eastEast", "info", 15000],
  ["9ADE", "westEast", "info", 15000],
  ["9ADF", "westWest", "info", 15000],
] as const)(
  "preserves the direction, severity and duration of %s in both log languages",
  (id, messageKey, severity, durationMs) => {
    for (const name of ["Brute Bomber", "브루트 봄버"]) {
      const current = cast(id, name);
      expect(current.alerts).toMatchObject([
        { messageKey, speechKey: messageKey, severity, durationMs },
      ]);
      expect(current.contentFailures).toEqual([]);
    }
    expect(cast(id, "Unrelated").alerts).toEqual([]);
  },
);
it.each([
  ["9429", "global.stackOnYou", "global.stackOnPlayer", "global.stackMarker", "alert"],
  ["93D5", "global.tankBusterOnYou", "global.tankBusterOnPlayer", "global.tankBuster", "info"],
])("keeps self, other and absent targets distinct for %s", (id, self, other, missing, severity) => {
  expect(cast(id, undefined, { id: "10000001", name: "Player" }).alerts).toMatchObject([
    { messageKey: self, severity: "alert" },
  ]);
  expect(cast(id, undefined, { id: "10000002", name: "Player" }).alerts).toMatchObject([
    { messageKey: other, severity, values: { player: "Player" } },
  ]);
  expect(cast(id).alerts).toMatchObject([{ messageKey: missing }]);
});
