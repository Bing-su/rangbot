import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Hydaelyn" };
const combat = { inGameCombat: "1", isGameEntering: "1" };
const document = timelineDocument.read(authored);
const ability = (id: string) => ({ id, source: boss.name });

it("follows observed mantles and clears the previous choice on entering crystals", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const holy = advance(pull, 44800, "Ability", ability("6598"));
  expect(holy.phaseId).toBe("opening/pull/first-mantle/highest-holy");
  const beforeJoin = advance(holy, 105000);
  expect(beforeJoin.phaseId).toBe(holy.phaseId);
  const joined = advance(holy, 107300, "Ability", ability("6F11"));
  expect(joined.phaseId).toBe("opening/third-crystallize");
  const adds = advance(joined, 136400, "Ability", ability("65BC"));
  expect(adds.phaseId).toBe("intermission/crystals");
  const afterAdds = advance(adds, 212300, "Ability", ability("65BB"));
  const parhelic = advance(afterAdds, 354000, "Ability", ability("6598"));
  expect(parhelic.phaseId).toBe("final/exodus/second-mantle/parhelic-circle");
  const finish = advance(parhelic, 485600, "Ability", ability("6695"));
  expect(finish.phaseId).toBe("final/lightwaves");
});

function anthelionFirst() {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  return advance(pull, 44800, "Ability", ability("6594"));
}

it("moves the third Crystallize clock when Aureole lands early on the Anthelion route", () => {
  const route = anthelionFirst();
  expect(route.phaseId).toBe("opening/pull/first-mantle/anthelion");
  expect(advance(route, 106499, "Ability", ability("6C91")).phaseId).toBe(route.phaseId);
  expect(advance(route, 106500, "Ability", ability("6C91")).phaseId).toBe(
    "opening/third-crystallize",
  );
  const joined = advance(route, 107000, "Ability", ability("6C91"));
  expect(joined.phaseId).toBe("opening/third-crystallize");
  expect(timelineRuntime.upcoming(joined, 10)).toContainEqual(
    expect.objectContaining({
      eventId: "opening/third-crystallize/crystallize-3164",
      remainingMs: 9300,
    }),
  );
  const repeatedAureole = advance(joined, 109000, "Ability", ability("6C91"));
  const crystallize = advance(repeatedAureole, 115600, "Ability", ability("659E"));
  expect(timelineRuntime.upcoming(crystallize, 10)).toContainEqual(
    expect.objectContaining({
      eventId: "opening/third-crystallize/equinox-3256",
      remainingMs: 9200,
    }),
  );
});

it.each([
  { observedAt: null, expectedEquinox: 127500 },
  { observedAt: 109000, expectedEquinox: 127500 },
  { observedAt: 111499, expectedEquinox: 129999 },
  { observedAt: 111500, expectedEquinox: 127500 },
])(
  "keeps the Anthelion timed fallback and late anchor at $observedAt",
  ({ observedAt, expectedEquinox }) => {
    const route = anthelionFirst();
    const joined =
      observedAt === null
        ? advance(route, 109000)
        : advance(route, observedAt, "Ability", ability("6F13"));
    expect(joined.phaseId).toBe("opening/third-crystallize");
    expect(timelineRuntime.upcoming(joined, 10)).toContainEqual(
      expect.objectContaining({
        eventId: "opening/third-crystallize/equinox-3256",
        remainingMs: expectedEquinox - joined.atMs,
      }),
    );
  },
);

it("warns on water at +5s only during Parhelion and consumes the assignment", () => {
  const entry = encounter(loadEncounterAssets("./encounters/06-ew/trials/hydaelyn-ex"));
  const run = encounterDriver(entry, "hydaelyn-ex");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "3E4" });
  run.log(1000, combatInput.cast("65B0", boss));
  const water = combatInput.action("659A", boss, {
    targetCount: 2,
    targetIndex: 1,
    actionSequence: "42",
  });
  expect(run.log(2000, water).alerts).toMatchObject([
    { messageKey: "crystallize", values: { crystal: "groups" } },
  ]);
  expect(run.log(2001, water).alerts).toEqual([]);
  expect(run.tick(6999).alerts).toEqual([]);
  expect(run.tick(7000).alerts).toMatchObject([{ messageKey: "global.healerGroups" }]);
  expect(run.log(7100, combatInput.cast("68C8", boss)).alerts).toMatchObject([
    { messageKey: "move.stack", durationMs: 4000 },
  ]);
});

it("keeps the latest Crystallize assignment across interleaved target batches", () => {
  const entry = encounter(loadEncounterAssets("./encounters/06-ew/trials/hydaelyn-ex"));
  const run = encounterDriver(entry, "hydaelyn-ex");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "3E4" });
  run.log(1000, combatInput.action("659A", boss, { actionSequence: "A1" }));
  run.log(2000, combatInput.action("659C", boss, { actionSequence: "A2" }));
  const trailing = combatInput.action("659A", boss, {
    targetCount: 2,
    targetIndex: 1,
    actionSequence: "0000a1",
  });
  expect(run.log(2001, trailing).alerts).toEqual([]);
  expect(run.log(3000, combatInput.cast("68C8", boss)).alerts).toMatchObject([
    { messageKey: "combo", values: { move: "stack", crystal: "spread" } },
  ]);
});
