import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r8s");
if (entry === undefined) {
  throw new Error("Missing R8S registration");
}
const registration = entry;
const boss = { id: "40000001", name: "Howling Blade" };
const player = { id: "10FF0001", name: "Player" };

function pack() {
  const run = encounterDriver(registration, "r8s-pack");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EF" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  run.log(100, combatInput.cast("A3C8", boss));
  run.log(200, combatInput.gain("1127", boss, player, "00", 21));
  run.log(300, "TargetIcon 1B:10FF0002:Other:0000:0000:0017:0000:0000:0000");
  run.log(400, "TargetIcon 1B:10FF0003:Another:0000:0000:0017:0000:0000:0000");
  return run;
}

it.each([
  [0.96, 1960, "info"],
  [3.96, 4960, "alarm"],
] as const)("keeps the %s-second Pack reminder at expiry", (duration, dueMs, severity) => {
  const run = pack();
  run.log(1000, combatInput.gain("B7D", boss, player, "00", duration));
  expect(run.tick(dueMs - 1).alerts).toEqual([]);
  expect(run.tick(dueMs).alerts).toMatchObject([
    { messageKey: "packElement", dueMs, severity, values: { element: "Stone", number: 1 } },
  ]);
});

it.each([
  combatInput.cast("A3CB", boss),
  combatInput.cast("A3C8", boss),
  combatInput.action("A82D", boss),
  "Director 21:80034E6C:4000000F:4EF:00:00:00",
])("cancels both Pack reminders at boundary %s", (boundary) => {
  const run = pack();
  run.log(1000, combatInput.gain("B7D", boss, player, "00", 0.96));
  run.log(1100, combatInput.gain("B7D", boss, player, "00", 3.96));
  run.log(1200, boundary);
  expect(run.tick(1960).alerts).toEqual([]);
  expect(run.tick(5060).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("clears old assignments and restarts Pack's group counters", () => {
  const run = pack();
  run.log(1000, combatInput.gain("B7D", boss, player, "00", 3.96));
  run.log(1200, combatInput.cast("A3C8", boss));
  expect(run.session.sharedState).toMatchObject({
    group: 0,
    element: null,
    predation: 0,
    surges: 0,
    firstTarget: null,
  });
  run.log(1300, combatInput.gain("1128", boss, player, "00", 21));
  run.log(1400, "TargetIcon 1B:10FF0002:Other:0000:0000:0017:0000:0000:0000");
  run.log(1500, "TargetIcon 1B:10FF0003:Another:0000:0000:0017:0000:0000:0000");
  run.log(2100, combatInput.gain("B7D", boss, player, "00", 3.96));
  expect(run.tick(4960).alerts).toEqual([]);
  expect(run.tick(6060).alerts).toMatchObject([
    {
      messageKey: "packElement",
      dueMs: 6060,
      severity: "alarm",
      values: { element: "Wind", number: 1 },
    },
  ]);
});
