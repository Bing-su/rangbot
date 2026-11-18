import { type EncounterTriggers, callout, isYou, responses } from "$src/content/api";

import type { State } from "./encounter";

export type Sweep = "left" | "right" | "frontOrSides";
const boss = "Herpekaris";
const sweepIds = ["8E71", "8E72", "8E73"] as const;
const safeSides: Partial<Record<string, Sweep>> = {
  "8E71": "left",
  "8E72": "right",
  "8E73": "frontOrSides",
};

export const herpekaris = [
  {
    id: "strident-shriek",
    eventKind: "StartsUsing",
    match: { abilityId: "8EA7", source: boss },
    updateState: ({ state }) => ({ ...state, sweeps: [] }),
    response: responses.aoe(),
  },
  {
    id: "collective-agony",
    eventKind: "StartsUsing",
    match: { abilityId: "8E79", source: boss },
    response: responses.stack(),
  },
  {
    id: "convulsive-crush",
    eventKind: "StartsUsing",
    match: { abilityId: "8EA6", source: boss },
    response: responses.tankBuster(),
  },
  {
    id: "poison-heart",
    eventKind: "StartsUsing",
    match: { abilityId: "9421", source: boss },
    condition: isYou,
    delayMs: 3000,
    response: responses.spread(),
  },
  {
    id: "venomspill-right",
    eventKind: "StartsUsing",
    match: { abilityId: ["924B", "8E66"], source: boss },
    response: responses.goLeft(),
  },
  {
    id: "venomspill-left",
    eventKind: "StartsUsing",
    match: { abilityId: ["8E64", "8E65"], source: boss },
    response: responses.goRight(),
  },
  {
    id: "sweeps-first",
    eventKind: "ActionEffect",
    match: { abilityId: sweepIds, source: boss },
    suppressMs: 10000,
    postRun: ({ event }) => {
      const side = safeSides[event.abilityId];
      if (side === undefined) {
        return undefined;
      }
      return {
        alerts: [
          side === "frontOrSides"
            ? callout("frontOrSides", { durationMs: 7000 })
            : callout("sideAvoidFront", { durationMs: 7000, values: { side } }),
        ],
      };
    },
  },
  {
    id: "sweeps-followup",
    eventKind: "ActionEffect",
    match: { abilityId: sweepIds, source: boss },
    delayMs: 7100,
    suppressMs: 10000,
    postRun: ({ state }) => {
      const [, second, third] = state.sweeps;
      const timing = { durationMs: 4500 };
      if (second === undefined || third === undefined) {
        return { alerts: [callout("watchRemainingSweeps", timing)] };
      }
      if (second === "frontOrSides" || third === "frontOrSides") {
        const side = second === "frontOrSides" ? third : second;
        return { alerts: [callout("sideAvoidRear", { ...timing, values: { side } })] };
      }
      return {
        alerts: [callout(second === "left" ? "leftRightAvoidRear" : "rightLeftAvoidRear", timing)],
      };
    },
  },
  {
    id: "sweep-sequence",
    eventKind: "StartsUsing",
    match: { abilityId: sweepIds, source: boss },
    postRun: ({ event, state }) => {
      const direction = safeSides[event.abilityId];
      if (direction === undefined || state.sweeps.includes(direction)) {
        return undefined;
      }
      const sweeps = [...state.sweeps, direction];
      const [first, second, third] = sweeps;
      if (first === undefined || second === undefined || third === undefined) {
        return { state: { ...state, sweeps } };
      }
      return {
        state: { ...state, sweeps },
        alerts: [
          callout("sweepSequence", {
            severity: "info",
            durationMs: 8000,
            values: { first, second, third },
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;
