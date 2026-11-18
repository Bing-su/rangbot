import { type EncounterTriggers, callout } from "$src/content/api";
import { memoryNpcId } from "$src/content/memory";

import { image, inP1 } from "./phase";
import type { State, TowerKind } from "./state";

const towerByNpc: Readonly<Partial<Record<string, TowerKind>>> = {
  "1EBFBB": "blue",
  "1EBFBC": "purple",
  "1EBFBD": "yellow",
  "1EBFBE": "eye",
  "1EBFBF": "fakeEye",
};

const towerByOffset: readonly TowerKind[] = [
  "blue",
  "blue",
  "purple",
  "yellow",
  "purple",
  "yellow",
  "fakeEye",
  "eye",
  "fakeEye",
  "eye",
];

export const towerTriggers: EncounterTriggers<State> = [
  {
    id: "image-tower-entities",
    eventKind: "CombatantMemory",
    condition: ({ event, state }) => inP1({ state }) && event.change !== "Remove",
    updateState: ({ event, state, world }) => {
      const kind = towerByNpc[memoryNpcId(event) ?? ""];
      if (kind === undefined) {
        return state;
      }
      const id = world.actor(event.id).id;
      if (id === undefined || state.towers.actors[id] === kind) {
        return state;
      }
      return {
        ...state,
        towers: { ...state.towers, actors: { ...state.towers.actors, [id]: kind } },
      };
    },
  },
  {
    id: "image-tower-pulse-reference",
    eventKind: "ActionEffect",
    match: { source: image, abilityId: "BAA9" },
    condition: inP1,
    suppressMs: 1000,
    updateState: ({ state, nowMs }) => ({
      ...state,
      towers: { ...state.towers, pulseAtMs: nowMs },
    }),
  },
  {
    id: "image-tower-wave-cannon-resolved",
    eventKind: "ActionEffect",
    match: { source: image, abilityId: "BAA8" },
    condition: ({ state }) => inP1({ state }) && !state.towers.cannonWarningDone,
    updateState: ({ state }) => ({
      ...state,
      towers: { ...state.towers, cannonWarningDone: true },
    }),
  },
  {
    id: "image-tower-animation",
    eventKind: "ActorControlExtra",
    match: { category: "019D", param1: "40", param2: "80" },
    condition: inP1,
    postRun: ({ event, state, world, nowMs }) => {
      const id = world.actor(event.id).id;
      if (id === undefined) {
        return undefined;
      }
      const { actors, highestId, pulseAtMs, cannonWarningDone } = state.towers;
      const actorNumber = Number.parseInt(id, 16);
      const knownKind = actors[id];
      // shortcut: actor order is inferred only during the early Wave Cannon window; prefer BNpcID whenever it was recorded.
      const inferOrder =
        highestId === null &&
        pulseAtMs !== null &&
        nowMs - pulseAtMs < 7400 &&
        (knownKind === undefined || knownKind === "blue");
      if (!cannonWarningDone && (knownKind === "blue" || inferOrder)) {
        return {
          state: {
            ...state,
            towers: {
              ...state.towers,
              highestId: inferOrder ? actorNumber : highestId,
              cannonWarningDone: true,
            },
          },
          alerts: [callout("waveCannonSpread")],
        };
      }
      const kind =
        knownKind ?? (highestId === null ? undefined : towerByOffset[highestId - actorNumber]);
      if (kind === "purple" || kind === "yellow") {
        return { alerts: [callout(kind === "purple" ? "imageTowerEast" : "imageTowerWest")] };
      }
      if (kind === "eye" || kind === "fakeEye") {
        const gaze = kind === "eye" ? "away" : "towards";
        return {
          state: { ...state, towers: { ...state.towers, gaze } },
          alerts: [callout(`imageGazeLater.${gaze}`, { severity: "info", durationMs: 4700 })],
        };
      }
      return undefined;
    },
  },
];
