import {
  type ActorReference,
  callout,
  hasCoordinate,
  matchTable,
  missingPositionRequest,
  onCast,
  positionEvidence,
  responses,
} from "$src/content/api";

import type { Trigger } from "./settings";
import {
  type Phase,
  athena,
  newCaloric,
  newClassical,
  newGaiaochos,
  newGenesis,
  newSuperchain,
  pallas,
} from "./state";

const doorPhases = matchTable<Phase>("abilityId", [
  ["82DA", "superchain1"],
  ["82F5", "palladion"],
  ["86FA", "superchain2a"],
  ["86FB", "superchain2b"],
]);
const cloneFreshness = { maxAgeMs: 1000 };

const firstParadeigma = {
  id: "paradeigma-clones",
  eventKind: "ActionEffect",
  match: { abilityId: "8314", source: "Thymou Idea" },
  condition: ({ state }) => state.paradeigma === 1,
  delayMs: 500,
  suppressMs: 10000,
  capture: ({ event, world }) => ({ actor: world.actor(event.sourceId).reference }),
  request: ({ capture, world }) =>
    missingPositionRequest(world, [capture.actor], cloneFreshness, {
      maxAgeMs: 1000,
      timeoutMs: 500,
    }),
  postRun: ({ capture, world, query }) => {
    const position = positionEvidence(world, capture.actor, cloneFreshness, query);
    let side = "unknown";
    if (position !== undefined) {
      side = position.y > 100 ? "S" : "N";
    }
    return { alerts: [callout("paradeigmaClones", { severity: "info", values: { side } })] };
  },
} satisfies Trigger<{ actor: ActorReference | null }>;

export const lifecycleTriggers = [
  {
    id: "athena-phase",
    eventKind: "StartsUsing",
    match: { source: athena, abilityId: doorPhases.keys },
    updateState: ({ state, event }) => {
      const phase = doorPhases.get(event.abilityId);
      return phase === undefined ? state : { ...state, phase, chain: newSuperchain() };
    },
  },
  {
    id: "athena-first-wing-marker",
    eventKind: "StartsUsing",
    match: { abilityId: ["82E7", "82E8"], source: athena },
    condition: ({ state }) => state.expectedMarker === null,
    updateState: ({ state, event }) => ({
      ...state,
      expectedMarker: event.abilityId === "82E8" ? 0x01a9 : 0x01aa,
    }),
  },
  {
    id: "pallas-opening",
    eventKind: "StartsUsing",
    match: { abilityId: "8682", source: pallas },
    updateState: ({ state }) => ({ ...state, expectedMarker: 0x01d4 }),
  },
  {
    id: "marker-offset",
    eventKind: "headMarker",
    updateState: ({ state, event }) => {
      if (state.markerOffset !== null || state.expectedMarker === null) {
        return state;
      }
      return { ...state, markerOffset: Number.parseInt(event.markerId, 16) - state.expectedMarker };
    },
  },
  {
    id: "pallas-phase",
    eventKind: "StartsUsing",
    match: { abilityId: ["8326", "8331", "8338", "833F"], source: pallas },
    updateState: ({ state, event }) => {
      switch (event.abilityId) {
        case "8326": {
          const gaiaochos = newGaiaochos(state.gaiaochos.round + 1);
          return {
            ...state,
            gaiaochos,
            phase: gaiaochos.round === 1 ? "gaiaochos1" : "gaiaochos2",
          };
        }
        case "8331": {
          const classical = newClassical(state.classical.round + 1);
          return {
            ...state,
            classical,
            phase: classical.round === 1 ? "classical1" : "classical2",
          };
        }
        case "8338": {
          const caloric = newCaloric(state.caloric.round + 1);
          return {
            ...state,
            phase: "caloric",
            caloric: caloric.round === 1 ? { ...caloric, beacons: state.caloric.beacons } : caloric,
          };
        }
        case "833F":
          return { ...state, phase: "pangenesis", genesis: newGenesis() };
        default:
          return state;
      }
    },
  },
] satisfies readonly Trigger[];

const commonTriggers = [
  onCast("on-the-soul", { abilityId: "8304", source: athena }, responses.aoe()),
  onCast(
    "ultima",
    { abilityId: ["8682", "86F6"], source: pallas },
    responses.aoe({ severity: "alert" }),
  ),
  {
    id: "paradeigma",
    eventKind: "StartsUsing",
    match: { abilityId: "82ED", source: athena },
    updateState: ({ state }) => ({ ...state, paradeigma: state.paradeigma + 1 }),
  },
  {
    id: "paradeigma-rays",
    eventKind: "StartsUsing",
    match: { abilityId: "82EE", source: "Anthropos" },
    condition: ({ state }) => state.paradeigma === 2,
    suppressMs: 1000,
    postRun: ({ event }) => {
      if (!hasCoordinate(event.x)) {
        return { diagnostic: "insufficientEvidence" };
      }
      const x = Math.round(event.x);
      const east = x > 110 || (x >= 90 && x < 100);
      return { alerts: [callout(east ? "insideEastOutsideWest" : "insideWestOutsideEast")] };
    },
  },
  {
    id: "tank-party-position",
    eventKind: "StartsUsing",
    match: { abilityId: ["82FF", "82FE"], source: athena },
    postRun: ({ event, world }) => {
      const tanksIn = event.abilityId === "82FF";
      const tank = world.player.isRole("tank");
      const key = tank ? "tanksOut" : "partyIn";
      if (tanksIn) {
        return { alerts: [callout(tank ? "tanksIn" : "partyOut")] };
      }
      return { alerts: [callout(key)] };
    },
  },
] satisfies readonly Trigger[];

export const common = [...commonTriggers, firstParadeigma] as const;
