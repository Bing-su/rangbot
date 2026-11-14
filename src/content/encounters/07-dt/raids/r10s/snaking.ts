import { type EncounterTriggers, callout, isYou, responses } from "$src/content/api";

import type { Snaking, State } from "./state";

const snakingFlags: Readonly<Record<string, Snaking>> = {
  "00020001": { element: "water", mechanic: "protean" },
  "00200010": { element: "water", mechanic: "stack" },
  "00800040": { element: "water", mechanic: "buster" },
  "02000100": { element: "fire", mechanic: "protean" },
  "08000400": { element: "fire", mechanic: "stack" },
  "20001000": { element: "fire", mechanic: "buster" },
};

const openingSnakingRounds = 4;

function advanceSnakingRound(
  round: number | null,
  snaking: Snaking,
  phase: State["phase"],
): number | null {
  // Firesnaking follows all four opening map rounds; a shorter history is incomplete.
  if (phase !== "one" && round !== null && round < openingSnakingRounds) {
    return null;
  }
  if (round === null || snaking.element !== "fire") {
    return round;
  }
  // Later busters interrupt the healer/melee/ranged swap order without advancing it.
  if (round >= openingSnakingRounds && snaking.mechanic === "buster") {
    return round;
  }
  return round + 1;
}

function swapRole(round: number, mechanic: Snaking["mechanic"]) {
  if (mechanic === "buster") {
    return "tank";
  }
  if (round === openingSnakingRounds + 1) {
    return "healer";
  }
  return round === openingSnakingRounds + 2 ? "melee" : "ranged";
}

export const snakingTriggers = [
  {
    id: "snaking-opening-cast",
    eventKind: "StartsUsing",
    match: { abilityId: "B5D9", source: "Red Hot" },
    condition: ({ state }) => state.phase === "one" && !state.snakingStarted,
    updateState: ({ state }) => ({ ...state, snakingRound: 0 }),
  },
  {
    id: "snaking-opening-action",
    eventKind: "ActionEffect",
    match: { abilityId: "B5D9", source: "Red Hot" },
    condition: ({ state }) => state.phase === "one" && !state.snakingStarted,
    updateState: ({ state }) => ({ ...state, snakingRound: 0 }),
  },
  {
    id: "snaking-flags",
    eventKind: "MapEffect",
    match: {
      location: ["16", "0F", "10", "15", "0E", "11", "14", "13", "12"],
      flags: ["00020001", "00200010", "00800040", "02000100", "08000400", "20001000"],
    },
    postRun: ({ event, state, world }) => {
      const snaking = snakingFlags[event.flags];
      if (snaking === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      if (state.snakings.some((pending) => pending.element === snaking.element)) {
        return {
          state: { ...state, snakings: [snaking], snakingRound: null, snakingStarted: true },
          diagnostic: "insufficientEvidence",
        };
      }
      // Water is always presented first, regardless of packet arrival order.
      const snakings =
        snaking.element === "water" ? [snaking, ...state.snakings] : [...state.snakings, snaking];
      const opening =
        !state.snakingStarted && state.phase === "one" && world.combatStart() !== undefined
          ? 0
          : null;
      const snakingRound = advanceSnakingRound(state.snakingRound ?? opening, snaking, state.phase);
      const next = {
        ...state,
        snakings: snakings.length > 1 ? [] : snakings,
        snakingRound,
        snakingStarted: true,
      };
      const [first, second] = snakings;
      if (first === undefined || second === undefined) {
        return { state: next };
      }
      if (snakingRound === null || snakingRound <= openingSnakingRounds) {
        return {
          state: next,
          alerts: [
            callout(snakingRound === null ? "snakingPairUnknown" : "snakingPair", {
              severity: "info",
              durationMs: 6000,
              values: {
                firstElement: first.element,
                firstMechanic: first.mechanic,
                secondElement: second.element,
                secondMechanic: second.mechanic,
              },
            }),
          ],
        };
      }
      return {
        state: next,
        alerts: [
          callout("snakingSwap", {
            severity: "info",
            durationMs: 6000,
            values: { mechanic: first.mechanic, role: swapRole(snakingRound, first.mechanic) },
          }),
        ],
      };
    },
  },
  {
    id: "firesnaking",
    eventKind: "StartsUsing",
    match: { abilityId: ["B381", "B5AE"], source: "Red Hot" },
    response: responses.bigAoe(),
  },
  {
    id: "snaking-debuff",
    eventKind: "GainsEffect",
    match: { effectId: ["136E", "136F"] },
    condition: isYou,
    updateState: ({ event, state }) => ({
      ...state,
      snakingDebuff: event.effectId === "136E" ? "fire" : "water",
    }),
    postRun: ({ event }) => ({
      alerts: [
        callout(event.effectId === "136E" ? "redTarget" : "blueTarget", { severity: "info" }),
      ],
    }),
  },
  {
    id: "snaking-debuff-cleanup",
    eventKind: "LosesEffect",
    match: { effectId: ["136E", "136F"] },
    condition: isYou,
    updateState: ({ state }) => ({ ...state, snakingDebuff: null }),
  },
  {
    id: "xtreme-snaking-debuff",
    eventKind: "GainsEffect",
    match: { effectId: ["12DB", "12DC"] },
    condition: isYou,
    // These announce the final-phase debuffs; only 136E/136F change targeting filters upstream.
    postRun: ({ event }) => ({
      alerts: [
        callout(event.effectId === "12DB" ? "redDebuff" : "blueDebuff", { severity: "info" }),
      ],
    }),
  },
  {
    id: "deep-varial",
    eventKind: "MapEffect",
    match: { location: ["02", "04"], flags: ["00800040", "08000400"] },
    postRun: ({ event }) => ({
      alerts: [
        callout("deepVarial", {
          severity: "info",
          values: {
            direction: event.location === "02" ? "N" : "S",
            mechanic: event.flags === "00800040" ? "stack" : "spread",
          },
        }),
      ],
    }),
  },
] satisfies EncounterTriggers<State>;
