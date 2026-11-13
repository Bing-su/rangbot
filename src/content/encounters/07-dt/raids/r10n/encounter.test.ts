import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-raid-r10n");
if (entry === undefined) {
  throw new Error("Missing R10N");
}
const registration = entry;
const red = { id: "40000001", name: "Red Hot" };

function driver() {
  const run = encounterDriver(registration, "r10n");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52A" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: "10000001",
    playerName: "Player",
    job: 24,
  });
  return run;
}

it.each([
  ["absent", "", false],
  ["blank", ":", false],
  ["zero", ":0000:0000:0000", false],
  ["another player", ":10000002:0000:0000", false],
  ["local player", ":10000001:0000:0000", true],
] as const)(
  "only calls Cutback Blaze for the local player when data0 is %s",
  (_, suffix, expected) => {
    const run = driver();
    const marker = "TargetIcon 1B:40000001:Red Hot:0000:0000:0298";
    const { alerts } = run.log(100, marker + suffix);
    expect(alerts.map(({ messageKey, dueMs }) => ({ messageKey, dueMs }))).toEqual(
      expected ? [{ messageKey: "coneSpread", dueMs: 100 }] : [],
    );
  },
);

it("uses the payload even when the marker target is the local player", () => {
  const run = driver();
  expect(
    run.log(100, "TargetIcon 1B:10000001:Player:0000:0000:0298:10000002:0000:0000").alerts,
  ).toEqual([]);
});

it("delivers Xtreme Spectacular at cast completion", () => {
  const run = driver();
  run.log(100, combatInput.cast("B5A1", red));
  expect(run.tick(1599).alerts).toEqual([]);
  expect(run.tick(1600).alerts).toMatchObject([{ messageKey: "spectacular", dueMs: 1600 }]);
});

it("counts each snaking wave once and calls middle for the observed fourth fire wave", () => {
  const run = driver();
  run.log(100, "257 101:80000000:00020001:06:00:0000");
  for (const [at, dir] of [
    [200, "S"],
    [3300, "SW"],
    [6400, "W"],
    [9500, "middle"],
  ] as const) {
    run.log(at, "TargetIcon 1B:10000002:Other:0000:0000:0296:0000:0000:0000");
    expect(
      run.log(at + 10, "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000").alerts,
    ).toMatchObject([{ messageKey: "snake", values: { element: "fire", dir } }]);
  }
});

it.each([422500, 424100])("resynchronizes the second cycle at %d ms", (at) => {
  const run = driver();
  run.log(1000, combatInput.action("B5A1", red));
  const cast = run.log(at, combatInput.cast("B582", red));
  expect(cast.structured?.frame.timelineError).toBeUndefined();
  expect(cast.structured?.frame.loops[0]?.iteration).toBe(1);
  expect(cast.structured?.frame.clocks.some(({ originMs }) => originMs === at - 2600)).toBe(true);
  const impact = run.log(at + 4700, combatInput.action("B582", red));
  expect(impact.structured?.frame.timelineError).toBeUndefined();
  expect(impact.structured?.frame.running).toBe(true);
});

it("drops the previous wave direction when the next tether has no position", () => {
  const run = driver();
  run.log(100, "271 10F:40000010:0:00:00:120:100:0");
  run.log(200, "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000");
  run.tick(300);
  expect(run.log(400, "263 107:40000002:B593:100:90:0:0").alerts).toMatchObject([
    { messageKey: "swell", values: { wave: "E", avoid: "N" } },
  ]);
  run.log(500, "Tether 23:40000002:Deep Blue:40000011:Wave:0000:0000:0174:00000000:0000:0000");
  run.tick(600);
  expect(run.log(700, "263 107:40000002:B593:100:90:0:0").alerts).toMatchObject([
    { messageKey: "swellUnknown" },
  ]);
});

it("does not recover at an ambiguous Sick Swell occurrence", () => {
  const run = driver();
  const frame = run.log(1000, combatInput.action("B590", { id: "40000002", name: "Deep Blue" }));
  expect(frame.structured?.frame.running).toBe(false);
});
