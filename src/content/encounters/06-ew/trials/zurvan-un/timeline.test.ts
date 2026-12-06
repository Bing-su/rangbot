import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/zurvan-un.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it } from "vite-plus/test";

import kdl from "./timeline.kdl?raw";

function registered() {
  const registration = registry.find(({ id }) => id === "ew-trial-zurvan-un");
  if (registration === undefined) {
    throw new Error("Missing Zurvan Unreal");
  }
  return registration;
}

it("preserves Zurvan's source schedule, observed repeats, and earlier Soar correction", () => {
  const { rows, diagnostics } = parseTimeline({ path: "zurvan-un.txt", source });
  expect(diagnostics).toEqual([]);
  const events = rows.filter((row) => row.kind === "event");
  const main = timelineDocument.read(kdl).phases.find(({ id }) => id === "fight/main");
  if (main === undefined) {
    throw new Error("Missing Zurvan schedule");
  }
  const repeats = main.enter.filter(({ from }) => from?.includes("fight/main") === true);
  const jumps = events.filter(({ jump }) => jump !== undefined);
  expect(jumps).toHaveLength(3);
  expect(repeats).toHaveLength(jumps.length);

  // The 283.1s Soar takes precedence through its 30-second late window.
  const earlierSoarWindowEnd = 313100;
  for (const jump of jumps) {
    const repeat = repeats.find(({ atMs }) => atMs === jump.atMs);
    if (repeat === undefined || jump.signal === undefined) {
      throw new Error(`Missing Zurvan repeat at ${jump.atMs} ms`);
    }
    const beforeMs = jump.name === "Soar" ? jump.atMs - earlierSoarWindowEnd : jump.beforeMs;
    expect(authoredSignal(repeat)).toEqual({
      ...jump.signal,
      atMs: jump.atMs,
      beforeMs,
      afterMs: jump.afterMs,
    });
    expect(repeat.resumeAtMs).toBe(jump.jump?.target);
    events[events.indexOf(jump)] = { ...jump, signal: undefined };
  }
  scheduleMatches(events, main, 0);
}, 5000);

it.each([false, true])(
  "recovers the Purge schedule and the next Metal Cutter warning with pull observed: %s",
  { timeout: 5000 },
  (observedPull) => {
    const run = encounterDriver(registered(), "zurvan-purge");
    run.next(combatInput.zone(1, 0, "485"));
    if (observedPull) {
      run.log(0, "260 104:0:0:1:0");
    }
    run.log(0, "260 104:0:1:0:1");
    expect(run.upcoming().length > 0).toBe(observedPull);
    run.log(
      30000,
      combatInput.action(
        "8559",
        { id: "40000001", name: "Zurvan" },
        {
          targetIndex: 1,
          targetCount: 2,
        },
      ),
    );
    expect(run.upcoming()).toContainEqual(
      expect.objectContaining({ id: "fight/main/metal-cutter-617", remainingMs: 21100 }),
    );
    expect(run.tick(47099).alerts).toEqual([]);
    expect(run.tick(47100).alerts).toMatchObject([{ messageKey: "global.tankCleaveCue" }]);
  },
);

it("binds the source's four-second warning and phase cooldown to every Metal Cutter", () => {
  const { rows } = parseTimeline({ path: "zurvan-un.txt", source });
  const events = rows.filter((row) => row.kind === "event");
  const purge = events.find(({ name }) => name === "the Purge");
  if (purge === undefined) {
    throw new Error("Missing Zurvan Purge boundary");
  }
  const expected = events
    .filter(({ name, visible }) => visible && /Metal Cutter/.test(name))
    .map(({ id, atMs }) => ({
      entryId: `fight/main/${id}`,
      beforeMs: 4000,
      suppressMs: atMs < purge.atMs ? 10000 : 16000,
    }));
  const { encounter } = encounterDriver(registered(), "zurvan-cue-coverage").session;
  const bindings = encounter.timelineTriggers
    .filter(({ messageKey }) => messageKey === "global.tankCleaveCue")
    .map(({ entryId, beforeMs, suppression }) => ({
      entryId,
      beforeMs,
      suppressMs: suppression?.durationMs,
    }));
  expect(expected.length).toBeGreaterThan(0);
  expect(bindings).toEqual(expected);
}, 5000);
