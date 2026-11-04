import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { hallowedDamage } from "$project/tests/reference/hallowed-damage";
import { pilotInput } from "$project/tests/reference/pilot-input";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it("attributes shifted and extended damage separately from observed Hallowed Ground", () => {
  const sourceId = "oopsy-fixture",
    targetId = "10FF0001",
    ability = examples.find(({ name, line }) => name === "Ability" && line.startsWith("21|"));
  if (ability === undefined) {
    throw new Error("Missing action fixture");
  }
  const module = hallowedDamage.create(),
    initial = pilotInput.create({ entries: [], zoneId: "123" }, sourceId, module),
    lines = [
      "[12:00:00.000] Territory 01:123:Example",
      ability.line,
      "[12:00:00.000] ChangePrimaryPlayer 02:10FF0001:Player",
      ability.line.replace("|10FF0001|", "|10FF0002|"),
      // Padded marker flags identify the same shifted damage slot.
      ability.line.replace("|750003|4620000|1B|F678000|", "|0000003e|0|750003|426B4001|"),
      "[12:00:00.000] StatusAdd 1A:52:Hallowed Ground:10.00:10FF0001:Player:10FF0001:Player:00:50000:50000",
      ability.line.replace(/^21\|/, "22|").replace("|750003|4620000|", "|750003|4621000|"),
      ability.line.replace("|750003|4620000|", "|750003||"),
      "[12:00:00.000] StatusRemove 1E:52:Hallowed Ground:0.00:10FF0001:Player:10FF0001:Player:00:50000:50000",
      ability.line.replace("|750003|4620000|", "|750003|4621000|"),
    ];
  let state = initial;
  const judgments = lines.map((line, index) => {
    state = pilotInput.step(state, {
      // The last hit before removal and the first hit after it share a source timestamp.
      elapsedMs: Math.min(index, 7),
      imported: false,
      kind: "log",
      line,
      sequence: index + 1,
      sourceId,
    });
    return state.pilot.data.last;
  });
  expect(judgments.slice(0, 4)).toEqual([undefined, undefined, undefined, undefined]);
  expect(judgments[4]).toMatchObject({
    actionId: "F67",
    actionKind: "Ability",
    damage: 82_538,
    immunity: "unknown",
    sourceId: "40024FD1",
    targetId,
  });
  expect(judgments[6]).toMatchObject({
    actionKind: "NetworkAOEAbility",
    damage: 0,
    immunity: "observed",
    immunityApplicationSequence: 6,
  });
  expect(judgments[7]).toMatchObject({ damage: undefined, immunity: "observed" });
  const afterRemoval = judgments[9];
  expect({
    damage: afterRemoval?.damage,
    immunity: afterRemoval?.immunity,
    immunityApplicationSequence: afterRemoval?.immunityApplicationSequence,
  }).toEqual({
    damage: 0,
    immunity: "unknown",
    immunityApplicationSequence: undefined,
  });
});
