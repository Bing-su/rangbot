import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Erichthonios" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

const registration = encounter(loadEncounterAssets("./encounters/06-ew/raids/p1s"));

function enter() {
  const driver = encounterDriver(registration, "p1s");
  driver.next({ kind: "zoneSnapshot", zoneId: "3EB", elapsedMs: 0 });
  driver.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  return driver;
}

it("uses the second shackle's duration and keeps counterpart information silent", () => {
  const run = enter();
  const first = run.log(22790, combatInput.gain("AB7", boss, player, "00", 13));
  expect(first.alerts).toMatchObject([{ messageKey: "farShacklesOnYou", durationMs: 11000 }]);
  const second = run.log(22890, combatInput.gain("AB6", boss, other, "00", 12));
  expect(second.alerts).toMatchObject([
    {
      messageKey: "closeShacklesOn",
      severity: "info",
      durationMs: 10000,
      values: { close: "Other" },
    },
  ]);
  expect(second.alerts[0]?.speechKey).toBeUndefined();
});

it("does not pair the next wave with a shackle whose counterpart was missed", () => {
  const run = enter();
  run.log(22800, combatInput.gain("AB7", boss, other, "00", 13));
  expect(run.log(420000, combatInput.gain("AB6", boss, player, "00", 13)).alerts).toMatchObject([
    { messageKey: "closeShacklesOnYou" },
  ]);
  expect(run.log(420100, combatInput.gain("AB7", boss, other, "00", 13)).alerts).toMatchObject([
    { messageKey: "farShacklesOn", values: { far: "Other" } },
  ]);
});
