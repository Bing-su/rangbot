import { type EncounterTriggers, callout, isYou } from "$src/content/api";

import type { State, VenomType } from "./state";

function venomOrder(durationMs: number): number {
  return [12000, 28000, 44000, 62000].indexOf(durationMs);
}
function venomType(effectId: string): VenomType {
  return effectId === "F5C" ? "alpha" : "beta";
}

function poisonMessage(poison: State["poison"], exploding: "short" | "long"): string {
  if (poison === null) {
    return "defamations";
  }
  return poison === exploding ? "defamationOnYou" : "avoidDefamations";
}

export const venom = [
  {
    id: "poison-tracker",
    eventKind: "GainsEffect",
    match: { effectId: "F5E" },
    condition: isYou,
    updateState: ({ event, state }) => ({
      ...state,
      poison: event.durationMs > 30000 ? "long" : "short",
    }),
  },
  {
    id: "poison-first",
    eventKind: "GainsEffect",
    match: { effectId: "F5E" },
    delayMs: 20000,
    suppressMs: 1000,
    postRun: ({ state }) => ({
      alerts: [callout(poisonMessage(state.poison, "short"), { durationMs: 6000 })],
    }),
  },
  {
    id: "poison-second",
    eventKind: "GainsEffect",
    match: { effectId: "F5E" },
    delayMs: 40000,
    suppressMs: 1000,
    postRun: ({ state }) => ({
      alerts: [callout(poisonMessage(state.poison, "long"), { durationMs: 6000 })],
    }),
  },
  {
    id: "poison-towers",
    eventKind: "GainsEffect",
    match: { effectId: "F5E" },
    condition: isYou,
    // Towers follow the opposite duration group's explosion.
    delayMs: ({ event }) => (event.durationMs > 30000 ? 26000 : 46000),
    alert: callout("towers"),
  },
  {
    id: "beeloved-collect",
    eventKind: "GainsEffect",
    match: { effectId: ["F5C", "F5D"] },
    postRun: ({ event, state }) => {
      const order = venomOrder(event.durationMs);
      if (order === -1) {
        return { diagnostic: "insufficientEvidence" };
      }
      const type = venomType(event.effectId);
      const players = state.venom[type].map((player, index) =>
        index === order ? { id: event.targetId, name: event.target } : player,
      );
      return { state: { ...state, venom: { ...state.venom, [type]: players } } };
    },
  },
  {
    id: "beeloved-player",
    eventKind: "GainsEffect",
    match: { effectId: ["F5C", "F5D"] },
    condition: isYou,
    delayMs: ({ event }) => Math.max(0, event.durationMs - 10000),
    postRun: ({ event, state }) => {
      const type = venomType(event.effectId) === "alpha" ? "beta" : "alpha";
      const partner = state.venom[type][venomOrder(event.durationMs)];
      return { alerts: [callout("mergePlayer", { values: { player: partner?.name ?? "???" } })] };
    },
  },
  {
    id: "beeloved-others",
    eventKind: "GainsEffect",
    match: { effectId: "F5C" },
    delayMs: ({ event }) => Math.max(0, event.durationMs - 10000),
    postRun: ({ event, state, world }) => {
      const order = venomOrder(event.durationMs);
      if (order === -1) {
        return { diagnostic: "insufficientEvidence" };
      }
      const alpha = state.venom.alpha[order];
      const beta = state.venom.beta[order];
      if (world.player.matches(alpha?.id) || world.player.matches(beta?.id)) {
        return {};
      }
      return {
        alerts: [
          callout("mergeOthers", {
            severity: "info",
            values: { alpha: alpha?.name ?? "???", beta: beta?.name ?? "???" },
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;
