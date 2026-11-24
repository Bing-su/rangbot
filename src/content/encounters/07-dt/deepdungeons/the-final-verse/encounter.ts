import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
} from "$src/content/api";
import {
  type ComboState,
  eater,
  finalVerseCombo,
  grief,
  vengeanceTriggers,
} from "$src/content/encounters/07-dt/deepdungeons/final-verse-mechanics";

import { type PositionState, positionTriggers } from "./positions";

export type State = PositionState & ComboState;

const bladeAndFollowup = finalVerseCombo.triggers<State>({
  durationMs: 9000,
  triggerIds: {
    blade: "blade-of-first-light",
    followup: "ball-of-fire-or-chains",
    move: "ball-of-fire-move",
  },
  bladeFirst: {
    blade: { sides: "AC21", middle: "AC22" },
    followup: { ball: "AC24", chains: "AC26" },
  },
  followupFirst: {
    blade: { sides: "AC27", middle: "AC28" },
    followup: { ball: "AC1D", chains: "AC20" },
  },
  bladeFinisher: "AC29",
});

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-the-final-verse",
  zoneId: ["50A", "535"],
  initialState: (): State => ({
    ...finalVerseCombo.initial,
    abyssalFrontBack: null,
    abyssalLeftRight: null,
    collectingExaflares: false,
    exaflares: [],
    firstWall: null,
    wallResolved: false,
  }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    ...vengeanceTriggers,
    ...bladeAndFollowup,
    {
      id: "bounds-of-sin-move",
      eventKind: "ActionEffect",
      match: { abilityId: "AC32", source: eater },
      delayMs: 3000,
      alert: callout("global.move"),
    },
    {
      id: "spinelash-bait",
      eventKind: "headMarker",
      match: { markerId: "00EA" },
      condition: isYou,
      alert: callout("laserOnYou"),
    },
    {
      id: "spinelash",
      eventKind: "StartsUsing",
      match: { abilityId: "B03E", source: grief },
      alert: callout("avoidLaser", { severity: "info" }),
    },
    {
      id: "vodoriga-minion",
      eventKind: "AddedCombatant",
      match: { npcNameId: "14039" },
      alert: callout("killExtraAdd", { severity: "info" }),
    },
    {
      id: "light-drain-aether",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC38", "AC39"], source: grief },
      delayMs: (context) =>
        context.event.abilityId === "AC38" ? 0 : beforeCastEnds(5000)(context),
      alert: callout("getLight"),
    },
    {
      id: "dark-drain-aether",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC3A", "AC3C"], source: eater },
      delayMs: (context) =>
        context.event.abilityId === "AC3A" ? 0 : beforeCastEnds(4000)(context),
      alert: callout("getDark"),
    },
    ...positionTriggers,
  ],
} satisfies EncounterDefinition<State>);
