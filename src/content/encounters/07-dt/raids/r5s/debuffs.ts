import { type EncounterTriggers, callout } from "$src/content/api";

import type { State } from "./state";

const orders = {
  alpha: ["third", "first", "second", "fourth"],
  beta: ["fourth", "second", "first", "third"],
};

export const debuffs = [
  {
    id: "burn-first",
    eventKind: "GainsEffect",
    match: { effectId: "116D" },
    condition: ({ event, state, world }) =>
      (state.disco === 1 || state.disco === 2) && world.player.matches(event.targetId),
    postRun: ({ state, event }) => {
      if (state.disco === 1) {
        return {
          alerts: [
            callout(event.durationMs < 25000 ? "shortBurn" : "longBurn", {
              severity: "info",
              durationMs: 7000,
            }),
          ],
        };
      }
      return {
        alerts: [callout(event.durationMs < 14000 ? "cleanse" : "bait", { durationMs: 9000 })],
      };
    },
  },
  {
    id: "burn-cleanse",
    eventKind: "GainsEffect",
    match: { effectId: "116D" },
    condition: ({ event, state, world }) =>
      state.disco === 1 && world.player.matches(event.targetId),
    delayMs: ({ event }) => Math.max(0, event.durationMs - 5000),
    alert: callout("cleanse", { countdownMs: 5000 }),
  },
  {
    id: "burn-second",
    eventKind: "GainsEffect",
    match: { effectId: "116D" },
    condition: ({ event, state, world }) =>
      state.disco === 2 && world.player.matches(event.targetId),
    delayMs: 11000,
    postRun: ({ event }) => ({
      alerts: [callout(event.durationMs < 14000 ? "bait" : "cleanse", { durationMs: 8000 })],
    }),
  },
  {
    id: "wavelength-order",
    eventKind: "GainsEffect",
    match: { effectId: ["116E", "116F"] },
    postRun: ({ state, event, world }) => {
      const group = event.effectId === "116E" ? "alpha" : "beta";
      const index = state[group];
      const next = { ...state, [group]: index + 1 };
      if (!world.player.matches(event.targetId)) {
        return { state: next };
      }
      return {
        state: next,
        alerts: [
          callout(`mergeOrder.${orders[group][index] ?? "unknown"}`, {
            severity: "info",
            durationMs: event.durationMs,
          }),
        ],
      };
    },
  },
  {
    id: "wavelength-reminder",
    eventKind: "GainsEffect",
    match: { effectId: ["116E", "116F"] },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    delayMs: ({ event }) => Math.max(0, event.durationMs - 5000),
    alert: callout("merge"),
  },
] satisfies EncounterTriggers<State>;
