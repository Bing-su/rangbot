import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const rhalgr = { id: "40000001", name: "Rhalgr" };
const naldthal = { id: "40000002", name: "Nald'thal" };
const nald = { id: "40000003", name: "Nald" };
const me = { id: "10000001", name: "Player" };
const entry = encounter(loadEncounterAssets("./encounters/06-ew/alliance/aglaia"));

function pull() {
  const run = encounterDriver(entry, "aglaia");
  run.next({ kind: "zoneSnapshot", zoneId: "41E", elapsedMs: 0 });
  run.log(1, `ChangePrimaryPlayer 02:${me.id}:${me.name}`);
  return run;
}

it("starts each Nald’thal route at the time indicated by its own prelude", () => {
  const idle = timelineRuntime.create(timelineDocument.read(timeline));
  const opening = advance(idle, 100, "SystemLogMessage", { id: "7DC", param1: "1052" });
  const scales = advance(opening, 350000, "StartsUsing", { id: "7125", source: naldthal.name });
  expect(scales.phaseId).toBe("naldthal/scales");
  const wayward = advance(scales, 506000, "Ability", { id: "710D", source: naldthal.name });
  expect(wayward.phaseId).toBe("naldthal/wayward");
  expect(timelineRuntime.project(wayward, { horizonMs: 9000, maxRows: 8 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "naldthal/wayward/wayward-soul-80034", remainingMs: 5100 }),
  );
  const firedUp = advance(scales, 509500, "StartsUsing", { id: "7112", source: naldthal.name });
  expect(firedUp.phaseId).toBe("naldthal/final");
  expect(timelineRuntime.project(firedUp, { horizonMs: 9000, maxRows: 8 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "naldthal/final/fired-up-i-81635", remainingMs: 4000 }),
  );
  expect(advance(wayward, 577900).phaseId).toBe("naldthal/final");
});

it.each([
  { atMs: 575900, id: "70E8" },
  { atMs: 578900, id: "70E9" },
])("aligns the final Wayward Soul rotation on As Above, So Below at $atMs", ({ atMs, id }) => {
  const idle = timelineRuntime.create(timelineDocument.read(timeline));
  const opening = advance(idle, 100, "SystemLogMessage", { id: "7DC", param1: "1052" });
  const scales = advance(opening, 350000, "StartsUsing", { id: "7125", source: naldthal.name });
  const wayward = advance(scales, 506000, "Ability", { id: "710D", source: naldthal.name });
  const final = advance(wayward, atMs, "Ability", { id, source: naldthal.name });
  expect(final.phaseId).toBe("naldthal/final");
  expect(timelineRuntime.upcoming(final, 10)).toContainEqual(
    expect.objectContaining({
      eventId: "naldthal/final/once-above-ever-below-80844",
      remainingMs: 14200,
    }),
  );
});

it("adds the meteor instruction only while Broken World is active", () => {
  const run = pull();
  run.log(70000, combatInput.cast("70A6", rhalgr));
  expect(run.log(89999, combatInput.cast("70A9", rhalgr)).alerts).toMatchObject([
    { messageKey: "redHalfAway" },
  ]);
  expect(run.log(90000, combatInput.cast("70A9", rhalgr)).alerts).toMatchObject([
    { messageKey: "redHalf" },
  ]);
});

it("waits for the matching stack color when the effect is delivered before the cast", () => {
  const run = pull();
  run.log(91000, combatInput.action("73AC", nald, { target: me }));
  run.log(91000, combatInput.cast("73AB", naldthal));
  expect(run.tick(91499).alerts).toEqual([]);
  expect(run.tick(91500).alerts).toMatchObject([
    { messageKey: "lineStackOn", values: { player: me.name } },
  ]);
  run.log(110000, combatInput.action("73AC", nald, { target: me }));
  expect(run.tick(110500).alerts).toEqual([]);
});
