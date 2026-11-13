import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r12n");
if (entry === undefined) {
  throw new Error("Missing R12N");
}
const registration = entry;
const boss = { id: "40000001", name: "Lindwurm" };
const transition = "Director 21:80000000:80000027:00:00:0000:00";

function driver() {
  const run = encounterDriver(registration, "r12n");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52E" });
  return run;
}

it.each([20000, 140000])("switches to the soft enrage on B492 at %d ms after recovery", (at) => {
  const run = driver();
  expect(run.log(1000, combatInput.action("B7C6", boss)).structured?.frame.phaseId).toBe(
    "p1/opening",
  );
  expect(run.log(at, combatInput.cast("B492", boss)).structured?.frame.phaseId).toBe("p1/enrage");
  const next = run.log(at + 63000, combatInput.cast("B492", boss)).structured?.frame;
  expect(next?.phaseId).toBe("p1/enrage");
  expect(next?.clocks.some(({ originMs }) => originMs === at + 63000)).toBe(true);
  expect(run.log(at + 64000, transition).structured?.frame.phaseId).toBe("p2/main");
});

it("repeats the normal sequence while B492 has not been seen", () => {
  const run = driver();
  run.log(1000, combatInput.action("B7C6", boss));
  expect(run.log(200500, combatInput.cast("B478", boss)).structured?.frame.phaseId).toBe(
    "p1/repeat",
  );
  expect(run.log(250000, combatInput.cast("B492", boss)).structured?.frame.phaseId).toBe(
    "p1/enrage",
  );
});

it("recovers into phase two by command regardless of the Director payload", () => {
  const run = driver();
  run.log(1000, "Director 21:80000000:80000026:10:02:330A:00");
  expect(run.current.structured?.frame.running).toBe(false);
  expect(run.log(2000, transition).structured?.frame.phaseId).toBe("p2/main");
  const second = run.log(62800, combatInput.action("BBD9", boss)).structured?.frame;
  expect(second?.loops[0]?.iteration).toBe(1);
  expect(second?.timelineError).toBeUndefined();
});

it("waits 300 ms to distinguish the burst blob patterns", () => {
  const run = driver();
  run.log(100, "273 111:40000010:019D:10:20:0:0");
  run.log(200, "273 111:40000011:019D:10:20:0:0");
  run.log(250, "273 111:40000012:019D:10:20:0:0");
  expect(run.tick(399).alerts).toEqual([]);
  expect(run.tick(400).alerts).toMatchObject([
    { messageKey: "moveAway", dueMs: 400, durationMs: 6600 },
  ]);
});

it("does not enter soft enrage in the gap between the two source windows", () => {
  const run = driver();
  run.log(1000, combatInput.action("B7C6", boss));
  // The recovered origin is -147300 ms; 109000 ms is fight time 256.3 seconds.
  expect(run.log(109000, combatInput.cast("B492", boss)).structured?.frame.phaseId).toBe(
    "p1/opening",
  );
});

it("uses both observed head positions and drops an incomplete pair", () => {
  const run = driver();
  run.log(100, "271 10F:40000010:0:00:00:80:100:0");
  run.log(200, "273 111:40000010:0197:11D3:0:0:0");
  expect(run.log(300, "273 111:40000011:0197:11D3:0:0:0").alerts).toEqual([]);
  run.log(400, "271 10F:40000011:0:00:00:120:100:0");
  run.log(500, "273 111:40000010:0197:11D3:0:0:0");
  expect(run.log(600, "273 111:40000011:0197:11D3:0:0:0").alerts).toMatchObject([
    { messageKey: "middle", dueMs: 600, durationMs: 7000 },
  ]);
});

it("waits for a different head after a repeated animation", () => {
  const run = driver();
  run.log(100, "271 10F:4000001A:0:00:00:80:100:0");
  run.log(110, "271 10F:4000001B:0:00:00:120:100:0");
  run.log(200, "273 111:4000001A:0197:11D3:0:0:0");
  expect(run.log(300, "273 111:4000001a:0197:11D3:0:0:0").alerts).toEqual([]);
  expect(run.log(400, "273 111:4000001B:0197:11D3:0:0:0").alerts).toMatchObject([
    { messageKey: "middle", dueMs: 400 },
  ]);
});
