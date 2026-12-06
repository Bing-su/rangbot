import { combatInput } from "$project/tests/helpers/combat-input";
import { type Session, encounterDriver } from "$project/tests/helpers/encounter-driver";
import {
  octupleOpening as firstFour,
  minotaur,
  octupleCast,
  octupleTelegraph,
  octupleRewind as rewinding,
} from "$project/tests/helpers/octuple-swipe";
import { registry } from "$src/content/registry";
import { alertPresentation } from "$src/engine/alert-presentation";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const floorSets = { "51-60": "450", "61-70": "451" };
const [front, back, right, left] = firstFour;
const repeating = [...firstFour, ...firstFour];

function enter(floors: keyof typeof floorSets, job: number = jobIds.WAR, logLanguage = "en") {
  const id = "ew-deep-dungeon-eureka-orthos-" + floors;
  const entry = registry.find((candidate) => candidate.id === id);
  if (entry === undefined) {
    throw new Error("Expected registered floor triggers for " + floors);
  }
  const run = encounterDriver(entry, id, logLanguage);
  run.next(combatInput.zone(1, 0, floorSets[floors]));
  run.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job });
  return run;
}

function swipe(run: ReturnType<typeof enter>, atMs: number, heading: number) {
  return run.log(atMs, octupleTelegraph(atMs, heading));
}

function visibleAlerts(frame: Session) {
  return [...alertPresentation.apply([], frame.alertChanges).visible, ...frame.alerts];
}

function playSwipes(run: ReturnType<typeof enter>, start: number, headings: readonly number[]) {
  return headings.flatMap((heading, index) =>
    visibleAlerts(swipe(run, start + 1000 * (index + 1), heading)),
  );
}

it.each([
  ["51-60", "7EF0", "Orthos Ice Sprite", "global.getOut"],
  ["51-60", "7EE5", "Orthos Big Claw", "global.goFront"],
  ["51-60", "7EEB", "Orthos Zaratan", "backThenFront"],
  ["51-60", "7EEC", "Orthos Zaratan", "frontThenBack"],
  ["51-60", "81A1", "Orthos Stingray", "global.getOut"],
  ["51-60", "81A2", "Orthos Stingray", "global.getUnder"],
  ["51-60", "801B", minotaur.name, "global.awayFromFront"],
  ["51-60", "7C83", minotaur.name, "global.getOut"],
  ["51-60", "7C84", minotaur.name, "global.getUnder"],
  ["61-70", "80BA", "Orthos Cobra", "global.goFront"],
  ["61-70", "80CF", "Orthos Palleon", "global.getOut"],
  ["61-70", "80D7", "Orthos Gowrow", "global.getBehind"],
  ["61-70", "80DA", "Orthos Gowrow", "global.goFront"],
  ["61-70", "80D3", "Orthos Falak", "global.getIn"],
  ["61-70", "80C7", "Orthos Basilisk", "global.awayFromFront"],
  ["61-70", "7ACD", "Aeturna", "global.getUnder"],
  ["61-70", "7ACC", "Aeturna", "global.getOut"],
] as const)("matches floor %s cast %s by %s", (floors, ability, name, messageKey) => {
  const run = enter(floors);
  const source = { id: minotaur.id, name };
  expect(run.log(100, combatInput.cast(ability, { ...source, name: "Other" })).alerts).toEqual([]);
  expect(run.log(200, combatInput.cast(ability, source)).alerts).toMatchObject([
    { messageKey, severity: "alert", dueMs: 200 },
  ]);
});

it.each([
  ["51-60", "819C", "C6", "오르토스 위미르"],
  ["61-70", "80B8", "C5", "오르토스 도마뱀"],
] as const)(
  "warns of floor %s spikes even when the preceding %s cast was missed",
  (floors, ability, effect, name) => {
    const enemy = { id: minotaur.id, name };
    const tank = enter(floors, jobIds.WAR, "ko");
    expect(tank.log(100, combatInput.cast(ability, enemy)).alerts).toMatchObject([
      { messageKey: "global.stunTarget", values: { target: name } },
    ]);

    const healer = enter(floors, jobIds.WHM, "ko");
    expect(healer.log(100, combatInput.gain(effect, enemy, player)).alerts).toEqual([]);
    expect(healer.log(200, combatInput.gain(effect, enemy, enemy)).alerts).toMatchObject([
      { messageKey: "stopAttackingTarget", values: { target: name }, dueMs: 200 },
    ]);
    expect(healer.log(300, combatInput.cast(ability, enemy)).alerts).toEqual([]);
  },
);

it("keeps Aqua Spear and Ferocity personal when log names overlap", () => {
  const spear = enter("51-60", jobIds.WAR, "ko");
  const rockfin = { id: minotaur.id, name: "오르토스 바위지느러미" };
  spear.log(100, combatInput.cast("7EF4", rockfin, { ...other, name: player.name }));
  spear.log(200, combatInput.cast("7EF4", rockfin));
  spear.log(300, combatInput.cast("7EF4", rockfin, { ...player, name: "Another display name" }));
  expect(spear.alerts).toMatchObject([
    { messageKey: "global.breakLineOfSight", values: { target: rockfin.name }, dueMs: 300 },
  ]);

  const aeturna = enter("61-70", jobIds.WAR, "ko");
  aeturna.log(100, "Tether 23:40000001:아이테르나:10000002:Player:0000:0000:0039:0:0:0");
  aeturna.log(200, "Tether 23:40000001:다른 적:10000001:Player:0000:0000:0039:0:0:0");
  aeturna.log(300, "Tether 23:40000001:아이테르나:10000001:Other:0000:0000:0039:0:0:0");
  expect(aeturna.alerts).toMatchObject([{ messageKey: "awayFromBoss", dueMs: 300 }]);
});

it.each([
  ["51-60", "7C81", minotaur],
  ["61-70", "7ACB", { id: minotaur.id, name: "Aeturna" }],
] as const)("announces the %s boss raidwide %s as Info", (floors, ability, source) => {
  const run = enter(floors);
  expect(run.log(100, combatInput.cast(ability, source)).alerts).toMatchObject([
    { messageKey: "global.aoe", severity: "info", dueMs: 100 },
  ]);
});

it("announces Aeturna's Steel Claw on the observed player", () => {
  const run = enter("61-70");
  const source = { id: minotaur.id, name: "Aeturna" };
  expect(run.log(100, combatInput.cast("7AD5", source, player)).alerts).toMatchObject([
    { messageKey: "global.tankBusterOnYou" },
  ]);
});

it.each([{}, { targetIndex: 1, targetCount: 2 }] as const)(
  "closes Octuple Swipe on a valid resolution %j and starts a fresh use",
  (options) => {
    const run = enter("51-60");
    expect(visibleAlerts(run.log(1000, octupleCast()))).toEqual([]);
    expect(playSwipes(run, 1000, repeating)).toMatchObject([
      { messageKey: "swipeRepeat", severity: "alert", durationMs: 18000, dueMs: 6000 },
    ]);
    const resolution = { ...options, actionSequence: "A1" };
    expect(run.log(11800, combatInput.action("7C80", minotaur, resolution)).alerts).toEqual([]);
    run.log(19000, octupleCast());
    const sibling =
      options.targetIndex === undefined
        ? { targetIndex: 1, targetCount: 2, actionSequence: "000000a1" }
        : { actionSequence: "000000a1" };
    expect(run.log(19001, combatInput.action("7C80", minotaur, sibling)).alerts).toEqual([]);
    expect(playSwipes(run, 19000, rewinding)).toMatchObject([
      { messageKey: "swipeRewind", severity: "alert", durationMs: 18000, dueMs: 24000 },
    ]);
  },
);

it.each([
  { eighthHeading: left, messageKey: "swipeRewind" },
  { eighthHeading: front, messageKey: "swipeRepeat" },
])(
  "interprets a surviving eighth heading as a valid fifth when rows 5–7 are missing",
  ({ eighthHeading, messageKey }) => {
    const run = enter("51-60");
    run.log(1000, octupleCast());
    expect(playSwipes(run, 1000, firstFour)).toEqual([]);
    expect(visibleAlerts(swipe(run, 9000, eighthHeading))).toMatchObject([
      { messageKey, dueMs: 9000 },
    ]);

    // The next opener starts fresh even if the previous effect is missing.
    run.log(19000, octupleCast());
    expect(playSwipes(run, 19000, rewinding)).toMatchObject([
      { messageKey: "swipeRewind", dueMs: 24000 },
    ]);
  },
);

it.each([
  ["swipeRepeat", [2.356, -0.785, 0.785, -2.356, 2.356, -0.785, 0.785, -2.356]],
  ["swipeRewind", [2.356, -0.785, 0.785, -2.356, -2.356, 0.785, -0.785, 2.356]],
] as const)("recognizes %s when the boss faces diagonally", (messageKey, headings) => {
  const run = enter("51-60");
  run.log(1000, octupleCast());
  expect(playSwipes(run, 1000, headings)).toMatchObject([{ messageKey, dueMs: 6000 }]);
});

it("retracts an Octuple route if a later heading contradicts it", () => {
  const run = enter("51-60");
  run.log(1000, octupleCast());
  expect(playSwipes(run, 1000, firstFour)).toEqual([]);
  const exact = alertPresentation.apply([], swipe(run, 6000, front).alertChanges);
  expect(exact.announce).toMatchObject([{ messageKey: "swipeRepeat", speechKey: "swipeRepeat" }]);
  const fallback = alertPresentation.apply(exact.visible, swipe(run, 7000, right).alertChanges);
  expect(fallback.visible).toMatchObject([{ messageKey: "avoidSwipes" }]);
  expect(fallback.announce).toMatchObject([
    { messageKey: "avoidSwipes", speechKey: "avoidSwipes" },
  ]);
  expect(playSwipes(run, 7000, [right, left])).toEqual([]);
});

it("warns generically when the fifth Octuple heading matches neither pattern", () => {
  const run = enter("51-60");
  run.log(1000, octupleCast());
  expect(playSwipes(run, 1000, [...firstFour, back, right, front])).toMatchObject([
    { messageKey: "avoidSwipes", dueMs: 6000 },
  ]);
});

it("warns generically once when the Octuple cast is missing", () => {
  const run = enter("51-60");
  expect(playSwipes(run, 1000, repeating)).toMatchObject([
    { messageKey: "avoidSwipes", dueMs: 2000 },
  ]);
});

it.each([true, false])(
  "warns again without the prior cleanup or new opener (prior start %s)",
  (observedStart) => {
    const run = enter("51-60");
    const first = observedStart ? run.log(1000, octupleCast()) : swipe(run, 1000, front);
    expect(visibleAlerts(first)).toMatchObject(
      observedStart ? [] : [{ messageKey: "avoidSwipes", dueMs: 1000 }],
    );
    swipe(run, 2000, back);

    expect(playSwipes(run, 60000, repeating)).toMatchObject([
      { messageKey: "avoidSwipes", dueMs: 61000 },
    ]);
  },
);

it("withholds a route when the fifth Octuple observation is beyond the cast", () => {
  const run = enter("51-60");
  run.log(1000, octupleCast());
  expect(playSwipes(run, 1000, firstFour)).toEqual([]);
  expect(visibleAlerts(swipe(run, 11801, front))).toMatchObject([
    { messageKey: "avoidSwipes", dueMs: 11801 },
  ]);
});

it.each([
  "260 104:0:0:0:1",
  "Director 21:80034E6C:4000000F:B5D:00:00:00",
  "Director 21:80034E6C:40000010:B5D:00:00:00",
] as const)("does not complete an Octuple cast across %s", (reset) => {
  const run = enter("51-60");
  run.log(100, "260 104:0:1:0:1");
  run.log(1000, octupleCast());
  playSwipes(run, 1000, firstFour);
  run.log(5500, reset);
  playSwipes(run, 5500, firstFour);
  expect(run.frames.flatMap(visibleAlerts).map(({ messageKey }) => messageKey)).toEqual([
    "avoidSwipes",
  ]);
});
