import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

import {
  collectDebuff,
  fireLayout,
  initialReplicationOne,
  replicationAssignment,
} from "./replication-one-model";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const clone = { id: "40000010", name: "Lindschrat" };
const party = Array.from({ length: 8 }, (_, index) => `1000000${index + 1}`);

function slamAt(id: string, x: number, y: number) {
  const fields = combatInput.action("B4D9", { ...clone, id }).split("|");
  fields[40] = String(x);
  fields[41] = String(y);
  fields[42] = "0";
  fields[43] = "0";
  return fields.join("|");
}

it("uses the first fire clone when both valid clones are observed", () => {
  const run = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(3, 1, combatInput.gain("CFB", boss, { id: "10000001", name: "Player" })),
    combatInput.log(4, 100, combatInput.action("B527", boss)),
  ]);
  run.log(150, "271 10F:40000010:0:00:00:105.5:105.5:0");
  run.log(151, "271 10F:40000011:0:00:00:110.5:110.5:0");
  run.log(200, slamAt("40000010", 105.5, 105.5));
  run.log(210, slamAt("40000011", 110.5, 110.5));
  run.log(500, "271 10F:40000010:0:00:00:95.5:95.5:0");
  expect(run.tick(1199).alerts).toEqual([]);
  const current = run.tick(1200);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "replicationBaitFire",
      dueMs: 1200,
      durationMs: 3000,
      values: { first: "NW", second: "SE" },
    },
  ]);
  expect(current.contentFailures).toEqual([]);
});

it("does not treat missing heading as evidence of a fire clone", () => {
  const run = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(3, 1, combatInput.gain("CFB", boss, { id: "10000001", name: "Player" })),
    combatInput.log(4, 100, combatInput.action("B527", boss)),
  ]);
  run.log(150, "261 105:Add:40000010:PosX:105:PosY:105:PosZ:0");
  run.log(200, slamAt("40000010", 105, 105));
  run.log(500, "261 105:Change:40000010:PosX:105:PosY:105:PosZ:0");
  expect(run.tick(1200).alerts).toEqual([]);
  // Fractional coordinates are sufficient even when heading is unavailable.
  run.log(1250, "261 105:Add:40000011:PosX:95.5:PosY:95.5:PosZ:0");
  run.log(1300, slamAt("40000011", 95.5, 95.5));
  run.log(1800, "261 105:Change:40000011:PosX:95.5:PosY:95.5:PosZ:0");
  expect(run.tick(2299).alerts).toEqual([]);
  expect(run.tick(2300).alerts).toMatchObject([
    {
      messageKey: "replicationBaitFire",
      dueMs: 2300,
      durationMs: 3000,
      values: { first: "NW", second: "SE" },
    },
  ]);
  expect(run.failures).toEqual([]);
});

it("does not use a replacement clone's position for an earlier slam", () => {
  const run = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(3, 1, combatInput.gain("CFB", boss, { id: "10000001", name: "Player" })),
    combatInput.log(4, 100, combatInput.action("B527", boss)),
  ]);
  run.log(150, "271 10F:40000010:0:00:00:105.5:105.5:0");
  run.log(200, slamAt("40000010", 105.5, 105.5));
  run.log(300, "261 105:Remove:40000010");
  run.log(400, "261 105:Add:40000010");
  run.log(500, "271 10F:40000010:0:00:00:95.5:95.5:0");
  const current = run.tick(1200);
  expect(current.alerts).toEqual([]);
  expect(current.contentFailures).toEqual([]);
});

it("requires full party evidence to establish an unmarked assignment and ignores exact refreshes", () => {
  let state = initialReplicationOne();
  for (const [index, id] of party.slice(0, 6).entries()) {
    state = collectDebuff(state, id, index < 2 ? "fire" : "dark");
  }
  expect(replicationAssignment(state, "10000008", undefined)).toBe("unknown");
  expect(replicationAssignment(state, "10000008", party)).toBe("unmarked");
  expect(collectDebuff(state, "10000001", "fire")).toBe(state);
  expect(replicationAssignment(collectDebuff(state, "10000001", "dark"), "10000008", party)).toBe(
    "unknown",
  );
});

it.each([false, true])("reports an unmarked player only with complete roster=%s", (roster) => {
  const prefix = [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000008:Player"),
  ];
  const run = runEncounter(registration.encounter, prefix);
  if (roster) {
    run.log(0, `PartyList 0B:8:${party.join(":")}`);
  }
  for (const [index, id] of party.slice(0, 6).entries()) {
    run.log(
      1 + index * 200,
      combatInput.gain(index < 2 ? "B79" : "CFB", boss, { id, name: "Other" }),
    );
  }
  const current = run.tick(1301);
  expect(current.alerts).toMatchObject([
    { messageKey: roster ? "replicationDebuffUnmarked" : "replicationDebuffUncertain" },
  ]);
});

it("keeps inner/outer plans separate and declines a center or cardinal observation", () => {
  expect(fireLayout({ x: 105, y: 105 })).toEqual({
    fireIn: "SE",
    fireOut: "NW",
    darkIn: "NW",
    darkOut: "SE",
  });
  expect(fireLayout({ x: 110, y: 110 })).toEqual({
    fireIn: "NW",
    fireOut: "SE",
    darkIn: "SE",
    darkOut: "NW",
  });
  expect(fireLayout({ x: 100, y: 100 })).toBeUndefined();
  expect(fireLayout({ x: 100, y: 110 })).toBeUndefined();
});

it.each([
  ["CFB", "replicationBaitFire", "NW", "SE"],
  ["B79", "replicationBaitDark", "SE", "NW"],
] as const)(
  "uses the observed fire clone's latest position for %s",
  (effect, messageKey, first, second) => {
    const { session: current } = runEncounter(registration.encounter, [
      combatInput.zone(1, 0, "52F"),
      combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
      combatInput.log(3, 1, combatInput.gain(effect, boss, { id: "10000001", name: "Player" })),
      combatInput.log(4, 100, combatInput.action("B527", boss)),
      combatInput.log(5, 150, "271 10F:40000010:0:00:00:105.5:105.5:0"),
      combatInput.log(6, 200, slamAt(clone.id, 105.5, 105.5)),
      combatInput.log(7, 500, "271 10F:40000010:0:00:00:95.5:95.5:0"),
      combatInput.tick(8, 1200),
    ]);
    expect(current.alerts).toMatchObject([{ messageKey, values: { first, second } }]);
    expect(current.contentFailures).toEqual([]);
  },
);

it.each([
  [86.9, "EastWest"],
  [87, "NorthSouth"],
  [113, "NorthSouth"],
  [113.1, "EastWest"],
] as const)("uses the actual cast x=%s for Winged Scourge", (x, location) => {
  for (const [ability, axis] of [
    ["B4DA", "NorthSouth"],
    ["B4DB", "EastWest"],
  ] as const) {
    const fields = combatInput.cast(ability, clone).split(":");
    fields[8] = String(x);
    const { session: current } = runEncounter(registration.encounter, [
      combatInput.zone(1, 0, "52F"),
      combatInput.log(2, 100, fields.join(":")),
    ]);
    expect(current.alerts).toMatchObject([{ messageKey: `replicationWinged${location}${axis}` }]);
  }
});
