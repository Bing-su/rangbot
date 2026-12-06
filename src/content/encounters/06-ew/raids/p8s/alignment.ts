import { type EncounterTriggers, callout, hasCoordinate, matchTable } from "$src/content/api";
import { sortBy } from "es-toolkit";

import { type State, source } from "./state";

const firstCounts = ["1DC", "1DE", "1E0", "1E2"] as const;
const firstEffects = new Map<string, Effect>([
  ["1DC", "fire"],
  ["1DE", "ice"],
  ["1E0", "stack"],
  ["1E2", "spread"],
]);
const shownEffects = matchTable("abilityId", [
  ["79C0", "spread"],
  ["79BF", "stack"],
  ["79BD", "fire"],
  ["79BE", "ice"],
]);
type Effect = "fire" | "ice" | "stack" | "spread";
const opposite = { fire: "ice", ice: "fire", stack: "spread", spread: "stack" } as const;
const purple = { effectId: "9F8", count: "209" } as const;

export const alignmentTriggers: EncounterTriggers<State> = [
  {
    id: "ashing-blaze",
    eventKind: "StartsUsing",
    match: { abilityId: ["79D7", "79D8"], source },
    postRun: ({ state, event }) => {
      const side = event.abilityId === "79D7" ? "right" : "left";
      const follow = state.alignmentFollowup;
      return {
        state: { ...state, alignmentFollowup: null },
        alerts: [callout(follow === null ? `side.${side}` : `alignment.${side}-${follow}`)],
      };
    },
  },
  {
    id: "inverse-magics",
    eventKind: "GainsEffect",
    match: { effectId: "D15" },
    condition: ({ state, event }) => !state.inverse.includes(event.targetId),
    postRun: ({ state, event }) => ({
      state: { ...state, inverse: [...state.inverse, event.targetId] },
      alerts: [callout("reversed", { severity: "info", values: { player: event.target } })],
    }),
  },
  {
    id: "alignment-targets-collect",
    eventKind: "GainsEffect",
    match: purple,
    condition: ({ state, event }) =>
      !state.alignmentTargets.some(({ id }) => id === event.targetId),
    postRun: ({ state, event, world }) => ({
      state: {
        ...state,
        alignmentTargets: [...state.alignmentTargets, { id: event.targetId, name: event.target }],
      },
      alerts: world.player.matches(event.targetId) ? [callout("alignmentOnYou")] : [],
    }),
  },
  {
    id: "alignment-purple-targets",
    eventKind: "GainsEffect",
    match: purple,
    delayMs: 300,
    suppressMs: 5000,
    postRun: ({ state }) => {
      const [player1, player2] = sortBy(state.alignmentTargets, ["name"]).map(({ name }) => name);
      return {
        state: { ...state, alignmentTargets: [] },
        alerts:
          player1 === undefined || player2 === undefined
            ? []
            : [
                callout("alignmentTargets", {
                  severity: "info",
                  speechKey: undefined,
                  values: { player1, player2 },
                }),
              ],
      };
    },
  },
  {
    id: "alignment-first",
    eventKind: "GainsEffect",
    match: { effectId: "9F8", count: firstCounts },
    postRun: ({ state, event }) => {
      const effect = firstEffects.get(event.count);
      const reversed = state.inverse.includes(event.targetId);
      if (effect === undefined) {
        return {};
      }
      if (
        !state.seenAlignmentResolution &&
        !reversed &&
        (effect === "stack" || effect === "spread")
      ) {
        return {
          state: { ...state, alignmentFollowup: opposite[effect] },
          alerts: [callout(`alignment.bait-${effect}`)],
        };
      }
      const action = reversed ? opposite[effect] : effect;
      return {
        alerts: [callout(`alignment.first-${action}`, { severity: reversed ? "alarm" : "alert" })],
      };
    },
  },
  {
    id: "alignment-second",
    eventKind: "ActionEffect",
    match: { abilityId: shownEffects.keys, source },
    suppressMs: 8000,
    postRun: ({ state, event }) => {
      const effect = shownEffects.get(event.abilityId);
      return {
        state: { ...state, seenAlignmentResolution: true },
        alerts:
          state.seenAlignmentResolution && effect !== undefined
            ? [callout(`alignment.second-${opposite[effect]}`)]
            : [],
      };
    },
  },
  {
    id: "end-of-days",
    eventKind: "StartsUsing",
    match: { abilityId: "7A8B" },
    postRun: ({ event }) => {
      const y = event.y;
      if (!hasCoordinate(y)) {
        return {};
      }
      if (Math.abs(y - 85) < 2) {
        return { alerts: [callout("secondRow", { severity: "info" })] };
      }
      if (Math.abs(y - 95) < 2) {
        return { alerts: [callout("frontRow", { severity: "info" })] };
      }
      return {};
    },
  },
];
