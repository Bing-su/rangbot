import {
  type EncounterDefinition,
  type EncounterTriggers,
  callout,
  defineEncounter,
  matchTable,
} from "$src/content/api";

import { diveTriggers } from "./dive";
import { dragonKingTriggers } from "./dragon-king";
import { dragonTriggers } from "./dragons";
import { interludeTriggers } from "./interludes";
import { openingTriggers } from "./opening";
import {
  type Phase,
  type State,
  adelphel,
  grinnaux,
  initialState,
  markers,
  nidhogg,
  thordan,
} from "./state";
import { thordanTriggers } from "./thordan";

const castPhases = matchTable<Phase>("abilityId", [
  ["62D4", "door"],
  ["63C8", "thordan"],
  ["6708", "nidhogg"],
  ["6B86", "thordan-return"],
]);
const effectPhases = matchTable<Phase>("abilityId", [
  ["6708", "nidhogg"],
  ["6667", "dragons"],
  ["71E4", "dragon-king"],
]);

function changePhase(state: State, phase: Phase) {
  if (phase === state.phase) {
    return state;
  }
  return {
    ...initialState(),
    phase,
    markerOffset: state.markerOffset,
    knights: state.knights,
    dragon: state.dragon,
  };
}

const progression: EncounterTriggers<State> = [
  {
    id: "cast-phase",
    eventKind: "StartsUsing",
    match: { abilityId: castPhases.keys, source: [adelphel, thordan, nidhogg] },
    updateState: ({ state, event }) => {
      const phase = castPhases.get(event.abilityId);
      if (phase === undefined || (phase === "door" && state.phase !== "door")) {
        return state;
      }
      return { ...changePhase(state, phase), brightwing: 1 };
    },
  },
  {
    id: "effect-phase",
    eventKind: "ActionExecution",
    match: { abilityId: effectPhases.keys, source: [thordan, nidhogg] },
    updateState: ({ state, event }) => {
      const phase = effectPhases.get(event.abilityId);
      return phase === undefined ? state : changePhase(state, phase);
    },
  },
  {
    id: "planar-prison",
    eventKind: "ActionExecution",
    match: { abilityId: "62E1", source: grinnaux },
    updateState: ({ state }) =>
      state.phase === "nidhogg" ? changePhase(state, "rescue") : { ...state, brightwing: 1 },
  },
  {
    id: "second-prison-spear",
    eventKind: "StartsUsing",
    match: { abilityId: "62E2", source: "Ser Zephirin" },
    condition: ({ state }) => state.phase === "nidhogg",
    updateState: ({ state }) => changePhase(state, "rescue"),
  },
  {
    id: "marker-offset",
    eventKind: "headMarker",
    condition: ({ state }) => state.markerOffset === null,
    updateState: ({ state, event }) => ({
      ...state,
      markerOffset:
        Number.parseInt(event.markerId, 16) -
        (state.phase === "door" ? markers.slash : markers.tripleLeap),
    }),
  },
];

export const encounter = defineEncounter({
  id: "ew-ultimate-dragonsongs-reprise",
  zoneId: "3C8",
  initialState,
  triggers: [
    ...progression,
    {
      id: "eyes-resentment",
      on: { kind: "timelineCue", eventId: "eyes/main/resentment-15102", beforeMs: 5000 },
      alert: callout("global.bleedAoe", { severity: "info" }),
    },
    {
      id: "mortal-vow",
      on: {
        kind: "timelineCue",
        eventId: [
          "dragons/main/mortal-vow-35430",
          "dragons/main/mortal-vow-35770",
          "dragons/main/mortal-vow-36111",
          "dragons/main/mortal-vow-36451",
          "dragons/main/mortal-vow-36791",
        ],
        beforeMs: 3700,
      },
      alert: {
        ...callout("mortalVow", { severity: "info", durationMs: 3700 }),
        resolve: (world, state) => {
          const holder = state?.vow;
          let variant = "vowSoon";
          if (holder !== null && holder !== undefined) {
            variant = world.player.matches(holder.id) ? "vowOnYou" : "vowOn";
          }
          return {
            messageKey: "mortalVow",
            values: { variant, player: holder?.name ?? "" },
          };
        },
      },
    },
    ...openingTriggers,
    ...thordanTriggers,
    ...diveTriggers,
    ...interludeTriggers,
    ...dragonTriggers,
    ...dragonKingTriggers,
  ],
} satisfies EncounterDefinition<State>);
