import { type EncounterTriggers, callout, isYou, responses } from "$src/content/api";

import type { State } from "./state";

function beatFromAbility(abilityId: string): 1 | 2 | 3 {
  if (abilityId === "9C24") {
    return 1;
  }
  return abilityId === "9C25" ? 2 : 3;
}

export const hearts = [
  {
    id: "beat-tracker",
    eventKind: "StartsUsing",
    match: { abilityId: ["9C24", "9C25", "9C26"] },
    updateState: ({ event, state }) => ({ ...state, beat: beatFromAbility(event.abilityId) }),
  },
  {
    id: "beat-recovery",
    eventKind: "ActionEffect",
    match: { abilityId: ["9C24", "9C25", "9C26"] },
    // A recovery checkpoint can be received after its cast-start observation was missed.
    updateState: ({ event, state }) => ({ ...state, beat: beatFromAbility(event.abilityId) }),
  },
  {
    id: "heart-debuff",
    eventKind: "GainsEffect",
    match: { effectId: ["F52", "F53", "F54"] },
    condition: (context) =>
      (context.state.beat === 1 || context.state.beat === 2) && isYou(context),
    delayMs: ({ state }) => (state.beat === 1 ? 17000 : 0),
    suppressMs: ({ state }) => (state.beat === 1 ? 120000 : 70000),
    postRun: ({ event, state }) => {
      if (state.beat === 1) {
        return { alerts: [callout("heart.one", { severity: "info" })] };
      }
      if (state.beat !== 2) {
        return {};
      }
      if (event.effectId === "F52") {
        return { alerts: [callout("heart.zero", { severity: "info" })] };
      }
      if (event.effectId === "F53") {
        return {
          state: { ...state, oneHeartStart: true },
          alerts: [callout("heart.oneStart", { severity: "info" })],
        };
      }
      return {};
    },
  },
  {
    id: "shared-buster",
    eventKind: "headMarker",
    match: { markerId: "0103" },
    response: responses.sharedTankBuster(),
  },
  {
    id: "tank-laser-collect",
    eventKind: "headMarker",
    match: { markerId: "01D7" },
    updateState: ({ event, state }) => ({
      ...state,
      tankTargets: [...state.tankTargets, event.targetId],
    }),
  },
  {
    id: "tank-laser",
    eventKind: "headMarker",
    match: { markerId: "01D7" },
    delayMs: 100,
    suppressMs: 5000,
    postRun: ({ state, world }) => ({
      state: { ...state, tankTargets: [] },
      alerts: [
        callout(
          state.tankTargets.some((id) => world.player.matches(id))
            ? "global.tankCleaveOnYou"
            : "avoidCleave",
        ),
      ],
    }),
  },
  {
    id: "spread-collect",
    eventKind: "headMarker",
    match: { markerId: "0203" },
    updateState: ({ event, state }) => ({
      ...state,
      spreadTargets: [...state.spreadTargets, event.targetId],
    }),
  },
  {
    id: "spread-towers",
    eventKind: "headMarker",
    match: { markerId: "0203" },
    delayMs: 100,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const marked = state.spreadTargets.some((id) => world.player.matches(id));
      const unmarked = state.oneHeartStart ? "global.getTowers" : null;
      const message = marked ? "avoidTowers" : unmarked;
      return {
        state: { ...state, spreadTargets: [], oneHeartStart: false },
        alerts: message === null ? [] : [callout(message)],
      };
    },
  },
  {
    id: "puddle",
    eventKind: "headMarker",
    match: { markerId: "00EA" },
    condition: isYou,
    alert: callout("puddle"),
  },
  {
    id: "party-stacks",
    eventKind: "headMarker",
    match: { markerId: "0205" },
    suppressMs: 1000,
    alert: callout("stacks", { severity: "info" }),
  },
] satisfies EncounterTriggers<State>;
