import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const geryon = { id: "40000001", name: "Geryon the Steer" };

function createRun() {
  const found = registry.find(({ id }) => id === "ew-dungeon-the-sildihn-subterrane");
  if (found === undefined) {
    throw new Error("Missing The Sil'dihn Subterrane");
  }
  const run = encounterDriver(found, "variant-sildihn-test");
  run.next(combatInput.zone(1, 0, "42D"));
  run.log(0, "260 104:0:0:1:0");
  return run;
}

it.each([
  { selector: "74DA", third: "avoidBoulders" },
  { selector: "74D9", third: undefined },
])(
  "warns on the boulder route only after the observed $selector route and 6.5 seconds",
  ({ selector, third }) => {
    const run = createRun();
    for (const [i, at] of [1000, 25000, 49000].entries()) {
      const cast = combatInput.cast("74C7", geryon, undefined, { castTimeSeconds: 5 });
      if (i === 2) {
        run.log(at - 50, combatInput.action(selector, geryon, { targetIndex: 1, targetCount: 2 }));
      }
      run.log(at, cast);
      run.tick(at + 6499);
      expect(run.tick(at + 6500).alerts.map(({ messageKey }) => messageKey)).toEqual(
        i < 2 ? ["standOnBlue"] : [third].filter((name) => name !== undefined),
      );
    }
    expect(run.failures).toEqual([]);
  },
);

it("keeps the newest catapult's barrel window if an earlier catapult's window expires", () => {
  const run = createRun();
  run.log(1000, combatInput.cast("74C7", geryon));
  run.log(15000, combatInput.cast("74C7", geryon));
  run.log(19000, combatInput.cast("74D1", geryon));
  run.log(32000, combatInput.cast("74D1", geryon));
  expect(
    run.alerts.filter(
      ({ messageKey }) => messageKey.endsWith("Behind") || messageKey === "behindOnBlue",
    ),
  ).toMatchObject([
    { messageKey: "behindOnBlue", dueMs: 19000 },
    { messageKey: "global.getBehind", dueMs: 32000 },
  ]);
});

it("recovers the catapult count from one effect when the earlier cast start is absent", () => {
  const run = createRun();
  run.log(1000, "SystemLogMessage 29:00:7DC:00:1070:00");
  run.log(16100, combatInput.cast("74C7", geryon, undefined, { castTimeSeconds: 5 }));
  run.log(21100, combatInput.action("74C7", geryon, { actionSequence: "30" }));
  expect(run.tick(22600).alerts).toMatchObject([{ messageKey: "standOnBlue" }]);
  run.log(
    42400,
    combatInput.action("74C7", geryon, { actionSequence: "31", targetIndex: 1, targetCount: 3 }),
  );
  run.log(42401, combatInput.action("74C7", geryon, { actionSequence: "0031" }));
  run.log(59000, "257|2021-04-26T14:21:48.0400000-04:00|800375A5|20000004|0A|0|0|0123456789abcdef");
  run.log(64100, combatInput.cast("74C7", geryon, undefined, { castTimeSeconds: 5 }));
  run.log(69100, combatInput.action("74C7", geryon, { actionSequence: "32" }));
  expect(run.tick(70599).alerts).toEqual([]);
  expect(run.tick(70600).alerts).toMatchObject([{ messageKey: "avoidBoulders" }]);
});
