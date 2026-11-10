import { combatInput } from "$project/tests/helpers/combat-input";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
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
  const inputs = [
    ...prefix,
    ...(roster ? [combatInput.log(3, 0, `PartyList 0B:8:${party.join(":")}`)] : []),
  ];
  const { current } = replay.run(registration.encounter, [
    ...inputs,
    ...party
      .slice(0, 6)
      .map((id, index) =>
        combatInput.log(
          4 + index,
          1 + index * 200,
          combatInput.gain(index < 2 ? "B79" : "CFB", boss, { id, name: "Other" }),
        ),
      ),
    combatInput.tick(10, 1301),
  ]);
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
    const fields = combatInput.action("B4D9", clone).split("|");
    fields[40] = "105.5";
    fields[41] = "105.5";
    fields[42] = "0";
    fields[43] = "0";
    const { current } = replay.run(registration.encounter, [
      combatInput.zone(1, 0, "52F"),
      combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
      combatInput.log(3, 1, combatInput.gain(effect, boss, { id: "10000001", name: "Player" })),
      combatInput.log(4, 100, combatInput.action("B527", boss)),
      combatInput.log(5, 150, "271 10F:40000010:0:00:00:105.5:105.5:0"),
      combatInput.log(6, 200, fields.join("|")),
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
    const { current } = replay.run(registration.encounter, [
      combatInput.zone(1, 0, "52F"),
      combatInput.log(2, 100, fields.join(":")),
    ]);
    expect(current.alerts).toMatchObject([{ messageKey: `replicationWinged${location}${axis}` }]);
  }
});
