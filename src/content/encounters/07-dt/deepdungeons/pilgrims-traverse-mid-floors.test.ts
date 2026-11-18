import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

function driver(floor: "31-40" | "41-50" | "51-60", zone: string, job = 24) {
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
    playerId: "10000001",
    playerName: "Player",
    job,
  });
  return run;
}

it.each([
  ["31-40", "504", "순례길 석병", "9E6D", "global.outOfMelee"],
  ["41-50", "505", "오그부나발리", "AA12", "standInQuicksand"],
] as const)(
  "warns on %s exactly three seconds before %s %s %s",
  (floor, zone, actor, ability, messageKey) => {
    const run = driver(floor, zone);
    run.log(
      100,
      combatInput.cast(ability, { id: "40000001", name: actor }).replace(":1.50:", ":8.00:"),
    );
    expect(run.tick(5099).alerts).toEqual([]);
    expect(run.tick(5100).alerts).toMatchObject([{ messageKey, dueMs: 5100 }]);
  },
);

it.each([
  [21, ["global.interruptTarget"]],
  [22, ["global.stunTarget"]],
  [24, []],
])("prioritizes interruption then stun for job %s", (job, expected) => {
  const run = driver("41-50", "505", job);
  const target = { id: "40000001", name: "순례길 아나콘다" };
  const frame = run.log(100, combatInput.cast("A37A", target));
  expect(frame.alerts.map(({ messageKey }) => messageKey)).toEqual(expected);
  expect(frame.contentFailures).toEqual([]);
});

it("keeps the Smoldering Scales lead and countdown", () => {
  const run = driver("51-60", "506");
  const monitor = { id: "40000001", name: "순례길 감시도마뱀" };
  run.log(100, combatInput.cast("A4E4", monitor, monitor).replace(":1.50:", ":8.00:"));
  expect(run.tick(7099).alerts).toEqual([]);
  expect(run.tick(7100).alerts).toMatchObject([
    {
      messageKey: "stopAttackingTarget",
      values: { target: monitor.name },
      dueMs: 7100,
      durationMs: 7000,
      countdownMs: 7000,
    },
  ]);
});
