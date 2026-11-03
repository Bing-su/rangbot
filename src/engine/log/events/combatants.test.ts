import { logInput as input } from "$src/engine/log/log-input";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it.each([
  "03|2026-11-03T12:00:00+09:00|40000001|Actor|||||||||||0||||||0|0123456789abcdef",
  "[12:00:00.000] AddCombatant 03:40000001:Actor:::::::::::0::::::0",
])("distinguishes missing combatant resources and coordinates from zero: %s", (line) => {
  expect(input.read(line).parsed).toMatchObject({
    event: { currentHp: "", heading: 0, kind: "AddedCombatant", mp: 0, x: "" },
    kind: "event",
  });
});

it.each([
  "261|2026-11-03T12:00:00+09:00|Change|40000001|Name||FutureField|01|Name|New|0123456789abcdef",
  "[12:00:00.000] 261 105:Change:40000001:Name::FutureField:01:Name:New",
])("retains the order, empty values and repeated keys of combatant changes: %s", (line) => {
  expect(input.read(line).parsed).toMatchObject({
    event: {
      entries: [
        ["Name", ""],
        ["FutureField", "01"],
        ["Name", "New"],
      ],
    },
    kind: "event",
  });
});
