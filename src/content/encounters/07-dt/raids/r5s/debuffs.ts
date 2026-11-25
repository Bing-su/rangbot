import { type EncounterTriggers, beforeEffectExpires, callout } from "$src/content/api";

import type { State } from "./state";

type AlphaMerge = { order: string; next: State["nextAlphaMerge"] };

function alphaMerge(durationMs: number, next: State["nextAlphaMerge"]): AlphaMerge {
  // Alpha is 40.5, 25.5, 25.5, 30.5s, or each is 2.5s shorter.
  if (durationMs >= 35000) {
    return { order: "third", next: "first" };
  }
  if (durationMs >= 27500) {
    return { order: "fourth", next: null };
  }
  return { order: next ?? "unknown", next: next === "first" ? "second" : null };
}

function betaMerge(durationMs: number): string {
  // Beta is 45.5, 30.5, 20.5, 25.5s, or each is 2.5s shorter.
  if (durationMs >= 40000) {
    return "fourth";
  }
  if (durationMs >= 27000) {
    return "second";
  }
  return durationMs >= 22000 ? "third" : "first";
}

// Initial durations are 23.5/31.5s in Disco 1 and 9/19s in Disco 2.
const firstDiscoDurationMs = 21000;

export const debuffs = [
  {
    id: "burn-first",
    eventKind: "GainsEffect",
    match: { effectId: "116D" },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    postRun: ({ event }) => {
      if (event.durationMs >= firstDiscoDurationMs) {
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
    condition: ({ event, world }) =>
      event.durationMs >= firstDiscoDurationMs && world.player.matches(event.targetId),
    delayMs: beforeEffectExpires(5000),
    alert: callout("cleanse", { countdownMs: 5000 }),
  },
  {
    id: "burn-second",
    eventKind: "GainsEffect",
    match: { effectId: "116D" },
    condition: ({ event, world }) =>
      event.durationMs < firstDiscoDurationMs && world.player.matches(event.targetId),
    delayMs: 11000,
    postRun: ({ event }) => ({
      alerts: [callout(event.durationMs < 14000 ? "bait" : "cleanse", { durationMs: 8000 })],
    }),
  },
  {
    id: "wavelength-alpha-order",
    eventKind: "GainsEffect",
    match: { effectId: "116E" },
    postRun: ({ state, event, world }) => {
      const merge = alphaMerge(event.durationMs, state.nextAlphaMerge);
      const next = { ...state, nextAlphaMerge: merge.next };
      if (!world.player.matches(event.targetId)) {
        return { state: next };
      }
      return {
        state: next,
        alerts: [
          callout(`mergeOrder.${merge.order}`, {
            severity: "info",
            durationMs: event.durationMs,
          }),
        ],
      };
    },
  },
  {
    id: "wavelength-beta-order",
    eventKind: "GainsEffect",
    match: { effectId: "116F" },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    postRun: ({ event }) => ({
      alerts: [
        callout(`mergeOrder.${betaMerge(event.durationMs)}`, {
          severity: "info",
          durationMs: event.durationMs,
        }),
      ],
    }),
  },
  {
    id: "wavelength-reminder",
    eventKind: "GainsEffect",
    match: { effectId: ["116E", "116F"] },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    delayMs: beforeEffectExpires(5000),
    alert: callout("merge"),
  },
] satisfies EncounterTriggers<State>;
