import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/sophia-un.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it } from "vite-plus/test";

import kdl from "./timeline.kdl?raw";

function registered() {
  const registration = registry.find(({ id }) => id === "ew-trial-sophia-un");
  if (registration === undefined) {
    throw new Error("Missing Sophia Unreal");
  }
  return registration;
}

it("preserves Sophia's source schedule and Execute jump on the same clock", () => {
  const { rows, diagnostics } = parseTimeline({ path: "sophia-un.txt", source });
  expect(diagnostics).toEqual([]);
  const events = rows.filter((row) => row.kind === "event");
  const jump = events.find((row) => row.jump !== undefined);
  const main = timelineDocument.read(kdl).phases.find(({ id }) => id === "fight/main");
  const repeat = main?.enter.find(({ from }) => from?.includes("fight/main") === true);
  if (main === undefined || jump?.signal === undefined || repeat === undefined) {
    throw new Error("Missing Sophia schedule or Execute repeat");
  }

  events[events.indexOf(jump)] = { ...jump, signal: undefined };
  scheduleMatches(events, main, 0);
  expect(authoredSignal(repeat)).toEqual({
    ...jump.signal,
    atMs: jump.atMs,
    beforeMs: jump.beforeMs,
    afterMs: jump.afterMs,
  });
  expect(repeat.resumeAtMs).toBe(jump.jump?.target);
}, 5000);

it.each([false, true])(
  "starts the intermission clock on Cloudy Heavens with pull observed: %s",
  { timeout: 5000 },
  (observedPull) => {
    const run = encounterDriver(registered(), "sophia-cloudy-heavens");
    run.next(combatInput.zone(1, 0, "461"));
    if (observedPull) {
      run.log(0, "260 104:0:0:1:0");
    }
    run.log(0, "260 104:0:1:0:1");
    expect(run.upcoming().length > 0).toBe(observedPull);
    run.log(
      90000,
      combatInput.action(
        "7DB8",
        { id: "40000001", name: "Sophia" },
        {
          targetIndex: 1,
          targetCount: 2,
        },
      ),
    );
    expect(run.upcoming()).toContainEqual(
      expect.objectContaining({
        id: "fight/main/horizontal-kenoma-vertical-kenoma-1209",
        remainingMs: 10300,
      }),
    );
  },
);

// These patterns and lead times come from the pinned cactbot timelineTriggers.
it.each([
  { pattern: /Gnosis/, messageKey: "global.knockback", beforeMs: 5000 },
  { pattern: /Onrush/, messageKey: "avoidDash", beforeMs: 5000 },
  { pattern: /Cintamani/, messageKey: "global.aoe", beforeMs: 4000 },
  { pattern: /Dischordant Cleansing/, messageKey: "cleansingPartners", beforeMs: 6000 },
  { pattern: /Quasar \(Snapshot\)/, messageKey: "baitMeteors", beforeMs: 6000 },
])(
  "binds $messageKey to every corresponding source row",
  { timeout: 5000 },
  ({ pattern, messageKey, beforeMs: expectedLeadMs }) => {
    const { rows } = parseTimeline({ path: "sophia-un.txt", source });
    const expected = rows.flatMap((row) =>
      row.kind === "event" && row.visible && pattern.test(row.name)
        ? [{ entryId: `fight/main/${row.id}`, beforeMs: expectedLeadMs }]
        : [],
    );
    const { encounter } = encounterDriver(registered(), "sophia-cue-coverage").session;
    const bindings = encounter.timelineTriggers
      .filter((rule) => rule.messageKey === messageKey)
      .map(({ entryId, beforeMs }) => ({ entryId, beforeMs }));
    expect(expected.length).toBeGreaterThan(0);
    expect(bindings).toEqual(expected);
  },
);
