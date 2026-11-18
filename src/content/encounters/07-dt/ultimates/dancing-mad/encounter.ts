import { type EncounterDefinition, responses } from "$src/content/api";

import { accretionTriggers } from "./accretion";
import { blackHoleTriggers } from "./black-holes";
import { bowelsTriggers } from "./bowels-of-agony";
import { grandCrossTriggers } from "./grand-cross";
import { grandCrossElementTriggers } from "./grand-cross-elements";
import { imageTriggers } from "./graven-image";
import { wingTriggers } from "./kefka-wings";
import { knockDownTriggers } from "./knock-down";
import { magicTriggers } from "./mystery-magic";
import { pathTriggers } from "./path-of-light";
import { kefka, phaseTriggers } from "./phase";
import { portentTriggers } from "./portents";
import { dancingMadSettings } from "./settings";
import { type State, initialMagic } from "./state";
import { towerTriggers } from "./towers";
import { trapTriggers } from "./traps";
import { blasterTriggers } from "./ultima-blaster";

export const encounter = {
  id: "dt-ultimate-dancing-mad",
  zoneId: "553",
  settings: dancingMadSettings,
  initialState: (): State => ({
    phase: "p1",
    magic: initialMagic(),
    image: { count: 0, tether: null, placements: {}, cannonTargets: [] },
    portents: {},
    grandCross: {
      openedAtMs: null,
      truth: {},
      recentNeo: null,
      recentChaos: null,
      personal: { first: {}, third: {} },
      shrieks: { first: {}, third: {} },
      wound: null,
      deathOrField: null,
      woundAnnounced: false,
      elements: {},
      mana: { started: false, releasedAfterMs: null, charged: {} },
    },
    accretion: { lines: {}, active: {}, observedTargets: [] },
    blaster: { jumpAtMs: null, first: null, rotation: null },
    knockDown: { target: null, firstPuddleSeen: false, secondStack: false, blizzardStarted: false },
    blackHoles: {
      maxAtMs: null,
      nextRound: 1,
      announced: 0,
      positions: {},
      tethers: {},
      kefka: null,
      kefkaSide: null,
      whiteHoleAnnounced: false,
    },
    bowels: {
      hero: null,
      wind: null,
      afterShockwave: false,
      players: {},
      durations: {},
      directions: {},
    },
    path: { forsakenAtMs: null, nextRound: 1, marks: {}, firstMarks: [], secondMarks: [] },
    trines: { startedAtMs: null, first: {}, facing: null },
    towers: { actors: {}, highestId: null, pulseAtMs: null, cannonWarningDone: false, gaze: null },
    traps: {},
  }),
  triggers: [
    ...phaseTriggers,
    ...magicTriggers,
    ...imageTriggers,
    ...trapTriggers,
    ...towerTriggers,
    ...portentTriggers,
    ...wingTriggers,
    ...pathTriggers,
    ...bowelsTriggers,
    ...blasterTriggers,
    ...accretionTriggers,
    ...blackHoleTriggers,
    ...knockDownTriggers,
    ...grandCrossTriggers,
    ...grandCrossElementTriggers,
    {
      id: "final-ultima-upsurge",
      eventKind: "StartsUsing",
      match: { source: kefka, abilityId: "C24A" },
      condition: ({ state }) => state.phase === "p5",
      response: responses.bigAoe(),
    },
  ],
} satisfies EncounterDefinition<State>;
