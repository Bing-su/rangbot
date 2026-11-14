import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-alliance-jeuno-first-walk");
if (registration === undefined) {
  throw new Error("Missing Jeuno registration");
}
const scenarios = [
  {
    boss: "fafnir",
    place: "141F",
    source: "Fafnir the Forgotten",
    ability: "9F91",
    boundary: 441000,
    late: 30000,
    next: "center-202718",
    remainingMs: 3100,
  },
  {
    boss: "ark-angels",
    place: "1420",
    source: "Ark Angel MR",
    ability: "A06A",
    boundary: 577600,
    late: 2500,
    next: "rampage-x4-line-indicators-303301",
    remainingMs: 4400,
  },
  {
    boss: "shadow-lord",
    place: "1418",
    source: "Shadow Lord",
    ability: "9F6A",
    boundary: 564100,
    late: 2500,
    next: "shadow-spawn-402610",
    remainingMs: 4300,
  },
];

describe.each(scenarios)("$boss loop", (scenario) => {
  it.each([0, 1])("ignores correction at the window end plus %i ms", (offset) => {
    const run = encounterDriver(registration, "jeuno-loop-expired");
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E0" });
    run.log(0, `SystemLogMessage 29:80000001:7DC:0:${scenario.place}:0`);
    const atMs = scenario.boundary + scenario.late + offset;
    run.tick(atMs);
    const before = run.upcoming();
    run.log(atMs, combatInput.action(scenario.ability, { id: "40000001", name: scenario.source }));
    expect(run.upcoming()).toEqual(before);
    expect(run.failures).toEqual([]);
  });

  it.each([-1000, 0, 1000, scenario.late - 1])(
    "corrects the repeated schedule at boundary %+i ms",
    (offset) => {
      const run = encounterDriver(registration, "jeuno-loop");
      run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E0" });
      run.log(0, `SystemLogMessage 29:80000001:7DC:0:${scenario.place}:0`);
      run.tick(Math.min(scenario.boundary, scenario.boundary + offset) - 1);
      run.log(
        scenario.boundary + offset,
        combatInput.action(scenario.ability, {
          id: "40000001",
          name: scenario.source,
        }),
      );
      expect(run.session.structured?.frame.phaseId).toBe(`${scenario.boss}/rotation`);
      expect(run.upcoming().find((row) => row.id.endsWith(`/${scenario.next}`))?.remainingMs).toBe(
        scenario.remainingMs,
      );
      expect(run.failures).toEqual([]);
    },
  );
});
