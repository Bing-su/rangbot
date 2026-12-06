import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDisplay } from "$src/engine/timeline/timeline-display";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Golbez" };
const marker = (id: string, actor: string, name: string) =>
  `TargetIcon 1B:${actor}:${name}:0000:0000:${id}:0000:0000:0000`;
const document = timelineDocument.read(authored);
const registration = encounter(loadEncounterAssets("./encounters/06-ew/trials/golbez-ex"));
const opening = () =>
  advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });

function enter() {
  const run = encounterDriver(registration, "golbez-ex");
  run.next({ kind: "zoneSnapshot", zoneId: "475", elapsedMs: 0 });
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  return run;
}

function pull() {
  const run = enter();
  run.log(0, "260 104:0:0:0:0");
  run.log(0, "260 104:0:1:0:1");
  return run;
}

it.each([
  ["8478", "out"],
  ["8479", "in"],
])("follows %s and converges at Dragon's Descent", (id, lane) => {
  const branch = advance(opening(), 159500, "Ability", { id, source: boss.name });
  expect(branch.phaseId).toBe(`fight/opening/shadow/${lane}`);
  expect(advance(branch, 188199).phaseId).toBe(branch.phaseId);
  const next = advance(branch, 188200);
  expect(next.phaseId).toBe("fight/first-descent");
  expect(timelineRuntime.project(next, { horizonMs: 15000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/first-descent/dragon-s-descent-4104",
      remainingMs: 10400,
    }),
  );
});

it("recovers each unresolved shadow choice at its scoped common successor", () => {
  const approach = advance(opening(), 172900, "Ability", { id: "84B8", source: boss.name });
  expect(approach.phaseId).toBe("fight/opening");
  const descent = advance(approach, 188200, "Ability", { id: "84B8", source: boss.name });
  expect(descent.phaseId).toBe("fight/first-descent");
  expect(timelineRuntime.project(descent, { horizonMs: 12000, maxRows: 8 }).rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/first-descent/dragon-s-descent-4104",
      remainingMs: 10400,
    }),
  );
  const gale = advance(descent, 302200, "Ability", { id: "8496", source: boss.name });
  expect(gale.phaseId).toBe("fight/first-gale");
  const secondDescent = advance(gale, 459000, "Ability", { id: "8494", source: boss.name });
  expect(secondDescent.phaseId).toBe("fight/second-descent");
  const final = advance(secondDescent, 590700, "Ability", { id: "8496", source: boss.name });
  expect(final.phaseId).toBe("fight/final");
  expect(timelineRuntime.project(final, { horizonMs: 10000, maxRows: 8 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/final/binding-cold-20093", remainingMs: 9300 }),
  );
});

it("keeps common attacks on the chosen or nominal Shadow clock", () => {
  const descent = advance(opening(), 188200, "Ability", { id: "84B8", source: boss.name });
  const gale = advance(descent, 302200, "Ability", { id: "8496", source: boss.name });
  const secondDescent = advance(gale, 459000, "Ability", { id: "8494", source: boss.name });
  const rounds = [
    {
      frame: descent,
      shadowMs: 225000,
      attacks: [
        ["Void Stardust (preview)", 6500],
        ["Void Stardust", 12600],
      ],
    },
    {
      frame: gale,
      shadowMs: 400400,
      attacks: [
        ["Void Stardust (preview)", 6500],
        ["Void Stardust", 12600],
      ],
    },
    {
      frame: secondDescent,
      shadowMs: 562600,
      attacks: [
        ["Phases of the Shadow (front)", 8700],
        ["Phases of the Shadow (back)", 12200],
      ],
    },
  ] as const;
  for (const { frame, shadowMs, attacks } of rounds) {
    const wanted = (name: string) => attacks.some(([attack]) => name === attack);
    // A late observation shifts the selected schedule; a missing one leaves the nominal clock.
    const selected = advance(frame, shadowMs + 800, "Ability", { id: "8479", source: boss.name });
    for (const [offset, previous] of [
      [800, selected],
      [0, frame],
    ] as const) {
      const current = advance(previous, shadowMs + 12000);
      const rows = timelineDisplay(
        current,
        timelineRuntime.project(current, { horizonMs: 15000, maxRows: 20 }),
      );
      expect(
        rows
          .filter((row) => row.kind === "event")
          .filter(({ name }) => wanted(name))
          .map(({ name, remainingMs }) => [name, remainingMs]),
      ).toEqual(attacks.map(([name, remainingMs]) => [name, remainingMs + offset]));
      expect(
        rows
          .filter((row) => row.kind === "choice")
          .flatMap(({ options }) => options.flatMap(({ actions }) => actions))
          .some(({ name }) => wanted(name)),
      ).toBe(false);
    }
  }
});

it("warns five seconds before the selected or nominal Flames of Eventide hit", () => {
  const observed = pull();
  observed.log(158500, combatInput.action("8479", boss));
  expect(observed.tick(158699).alerts).toEqual([]);
  expect(observed.tick(158700).alerts).toMatchObject([{ messageKey: "global.tankCleaveCue" }]);
  expect(observed.tick(159700).alerts).toEqual([]);

  const nominal = pull();
  expect(nominal.tick(159699).alerts).toEqual([]);
  expect(nominal.tick(159700).alerts).toMatchObject([{ messageKey: "global.tankCleaveCue" }]);
  nominal.log(160000, combatInput.action("8478", boss));
  expect(nominal.tick(160200).alerts).toEqual([]);
});

it("consumes Azdaja's Shadow when advancing the front-back sequence", () => {
  const run = enter();
  run.log(1000, combatInput.cast("8479", boss));
  expect(run.log(5000, combatInput.cast("86E7", boss)).alerts).toMatchObject([
    { messageKey: "backFrontSpread" },
  ]);
  expect(run.log(10000, combatInput.action("86E7", boss)).alerts).toMatchObject([
    { messageKey: "frontSpread" },
  ]);
  expect(run.log(20000, combatInput.cast("86E7", boss)).alerts).toMatchObject([
    { messageKey: "backThenFront" },
  ]);
});

it.each([false, true])(
  "keeps subsequent Dragon's Descent targets independent when a previous flare was omitted (%s)",
  (missedFlare) => {
    const run = enter();
    run.log(195000, marker("01DA", "10000002", "Two"));
    run.log(195010, marker("01D9", "10000003", "Three"));
    if (!missedFlare) {
      run.log(195020, marker("01D9", "10000004", "Four"));
    }
    expect(run.alerts.map(({ messageKey }) => messageKey)).toEqual(missedFlare ? [] : ["getTower"]);
    const shadow = { id: "40000003", name: "Shadow Dragon" };
    const descent = missedFlare
      ? combatInput.action("8498", shadow, { targetIndex: 2, targetCount: 8 })
      : combatInput.action("8498", shadow);
    run.log(198600, descent);
    expect(run.log(466000, marker("01DA", "10000005", "Five")).alerts).toEqual([]);
    expect(run.log(466010, marker("01D9", "10000001", "Player")).alerts).toMatchObject([
      { messageKey: "flareOnYou" },
    ]);
    expect(run.log(466020, marker("01D9", "10000004", "Four")).alerts).toEqual([]);
  },
);
