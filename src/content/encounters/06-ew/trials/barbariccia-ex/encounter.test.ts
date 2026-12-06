import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Barbariccia" };
const you = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function enter() {
  const run = encounterDriver(
    encounter(loadEncounterAssets("./encounters/06-ew/trials/barbariccia-ex")),
    "barbariccia-ex",
  );
  run.next({ kind: "zoneSnapshot", zoneId: "430", elapsedMs: 0 });
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  return run;
}

it("uses the first assignment to predict the later Hair Raid follow-up", () => {
  const run = enter();
  expect(run.log(100, combatInput.cast("757E", boss)).alerts).toMatchObject([
    { messageKey: "global.getIn", durationMs: 3000 },
  ]);
  expect(run.log(2000, combatInput.cast("75A6", boss)).alerts).toMatchObject([
    { messageKey: "global.spread" },
  ]);
  expect(run.log(4000, combatInput.action("757F", boss)).alerts).toMatchObject([
    { messageKey: "spreadOut" },
  ]);
  expect(run.log(20000, combatInput.cast("757C", boss)).alerts).toMatchObject([
    { messageKey: "wallThenStack", durationMs: 5000 },
  ]);
  expect(run.log(22000, combatInput.cast("75A7", boss)).alerts).toEqual([]);
  run.log(30000, combatInput.cast("75B2", boss));
  expect(run.log(32000, combatInput.cast("757C", boss)).alerts).toMatchObject([
    { messageKey: "wall" },
  ]);
});

it("resolves the unmarked partner stack after collecting personal targets", () => {
  const run = enter();
  run.log(100, combatInput.cast("75A8", boss, other));
  expect(run.log(200, combatInput.cast("7413", boss, you)).alerts).toMatchObject([
    { messageKey: "global.spread" },
  ]);
  expect(run.tick(600).alerts).toEqual([]);
  run.log(10000, combatInput.cast("75A8", boss, other));
  expect(run.tick(10499).alerts).toEqual([]);
  expect(run.tick(10500).alerts).toMatchObject([{ messageKey: "partnerStackUnmarked" }]);
});

it("calls bait middle after the second Blow Away despite an interleaved target row", () => {
  const run = enter();
  run.log(234800, combatInput.action("7595", boss, { actionSequence: "1A" }));
  run.log(489000, combatInput.action("7595", boss, { actionSequence: "1B" }));
  run.log(
    489001,
    combatInput.action("7595", boss, {
      actionSequence: "001a",
      targetIndex: 1,
      targetCount: 8,
    }),
  );
  for (const at of [505000, 506500, 508000]) {
    run.log(at, combatInput.cast("7596", boss));
  }
  expect(run.log(509500, combatInput.cast("7596", boss)).alerts).toMatchObject([
    { messageKey: "baitMiddle" },
    { messageKey: "puddleNumber", severity: "info", values: { count: 4 } },
  ]);
});
