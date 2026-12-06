import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { definitions } from "$src/resources/protocol/log-lines";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "King Thordan" };
const document = timelineDocument.read(authored);

function enter() {
  const entry = encounter(loadEncounterAssets("./encounters/06-ew/trials/thordan-un"));
  const run = encounterDriver(entry, "thordan-un");
  run.next({ kind: "zoneSnapshot", zoneId: "497", elapsedMs: 0 });
  return run;
}

function thrust(name: string, id: string, heading: number) {
  const ability = definitions.find(({ type }) => type === "21");
  const fields = combatInput.action("89B7", { name, id }).split("|");
  if (ability === undefined || !("heading" in ability.fields)) {
    throw new Error("Missing Ability heading field");
  }
  fields[ability.fields.heading] = String(heading);
  return fields.join("|");
}

it("loops at the authored Bladedance stage and proceeds on the next wave's spawn", () => {
  const start = advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const knights = advance(start, 82400, "Ability", { id: "89BA", source: boss.name });
  expect(knights.phaseId).toBe("fight/knights");
  expect(advance(knights, 299499).phaseId).toBe("fight/knights");
  const blades = advance(knights, 299500);
  expect(blades.phaseId).toBe("fight/blades");
  expect(timelineRuntime.project(blades, { horizonMs: 20000, maxRows: 20 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/blades/divine-right-2329", remainingMs: 16100 }),
  );
  const next = advance(blades, 310000, "Ability", { id: "89B7", source: "Ser Grinnaux" });
  expect(next.phaseId).toBe("fight/storm");
  expect(timelineRuntime.project(next, { horizonMs: 10000, maxRows: 20 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/storm/hiemal-storm-3596", remainingMs: 7600 }),
  );
});

it("uses the three knight headings at +500ms and consumes the collection", () => {
  const run = enter();
  run.log(82400, combatInput.action("89BA", boss));
  run.log(131000, thrust("Ser Ignasse", "40000011", Math.PI));
  run.log(131100, thrust("Ser Paulecrain", "40000012", Math.PI / 2));
  run.log(131200, thrust("Ser Vellguine", "40000013", Math.PI / 4));
  expect(run.tick(131499).alerts).toEqual([]);
  expect(run.tick(131500).alerts).toContainEqual(
    expect.objectContaining({ messageKey: "safeThrust", values: { first: "NE", second: "SW" } }),
  );
  expect(run.log(132000, thrust("Ser Ignasse", "40000011", Math.PI)).alerts).toEqual([]);
});

it("does not advance the Knights phase on an older execution's target row", () => {
  const run = enter();
  run.log(1000, combatInput.action("89CB", boss, { actionSequence: "A1" }));
  expect(
    run.log(2000, combatInput.action("89CB", boss, { actionSequence: "A2" })).sharedState,
  ).toMatchObject({ phase: 4 });
  const trailing = combatInput.action("89CB", boss, {
    actionSequence: "0000a1",
    targetIndex: 1,
    targetCount: 2,
  });
  expect(run.log(2001, trailing).sharedState).toMatchObject({ phase: 4 });
});
