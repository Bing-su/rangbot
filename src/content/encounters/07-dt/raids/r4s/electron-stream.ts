import { type EncounterTriggers, callout, isYou } from "$src/content/api";

import { readR4sOptions } from "./settings";
import type { State } from "./state";

export const electronStream = [
  {
    id: "roll",
    eventKind: "ActionEffect",
    match: { abilityId: ["95D2", "95D3"], source: "Wicked Thunder" },
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "95D2" ? "rollEast" : "rollWest")],
    }),
  },
  {
    id: "stream-debuff",
    eventKind: "GainsEffect",
    match: { effectId: ["FA0", "FA1"] },
    condition: (context) => context.state.phase === "door" && isYou(context),
    updateState: ({ state, event }) => ({
      ...state,
      streamColor: event.effectId === "FA0" ? "blue" : "yellow",
    }),
  },
  {
    id: "electron-stream",
    eventKind: "StartsUsing",
    match: { abilityId: ["95D6", "95D7"], source: "Wicked Thunder" },
    postRun: ({ state, event, world }) => {
      if (state.streamColor === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const side: State["streamSide"] =
        (state.streamColor === "yellow") === (event.abilityId === "95D6") ? "N" : "S";
      const next = { ...state, streamSide: side };
      const job = world.player.job();
      const role = job.kind === "available" ? job.definition?.combatRole : undefined;
      if (role === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      let move: string = side;
      // After a cold start, the absolute side is known even when the prior side is not.
      if (state.seenConductor && state.streamSide !== null) {
        move = state.streamSide === side ? "stay" : "swap";
      }
      return {
        state: next,
        alerts: [
          callout(role === "tank" ? "streamTank" : "streamOther", {
            severity: move === "stay" ? "info" : "alert",
            values: { move },
          }),
        ],
      };
    },
  },
  {
    id: "conductor-debuff",
    eventKind: "GainsEffect",
    match: { effectId: ["FA2", "FA3", "FA4", "FA5", "FA6"] },
    condition: isYou,
    postRun: ({ state, event, world, context }) => {
      const next = { ...state, seenConductor: true };
      const strategy = readR4sOptions(context.options).ionCluster;
      let suffix = "";
      if (strategy === "DN" && (event.effectId === "FA4" || event.effectId === "FA5")) {
        const job = world.player.job();
        const role = job.kind === "available" ? job.definition?.combatRole : undefined;
        if (role === undefined) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        suffix = role === "dps" ? "Dps" : "Support";
      }
      return {
        state: next,
        alerts: [callout(`conductor.${strategy}.${event.effectId}${suffix}`, { durationMs: 5000 })],
      };
    },
  },
  {
    id: "wicked-jolt",
    eventKind: "StartsUsing",
    match: { abilityId: "95F0" },
    postRun: ({ event, world }) => {
      if (world.player.matches(event.targetId)) {
        return { alerts: [callout("global.tankBusterOnYou")] };
      }
      const job = world.player.job();
      const role = job.kind === "available" ? job.definition?.combatRole : undefined;
      if (role === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      if (role === "tank") {
        return { alerts: [callout("tankSwap", { severity: "alarm" })] };
      }
      if (event.target === "" || world.actor(event.sourceId).matches(event.targetId)) {
        return { alerts: [callout("global.tankBuster")] };
      }
      return {
        alerts: [callout("global.tankBusterOnPlayer", { values: { player: event.target } })],
      };
    },
  },
] satisfies EncounterTriggers<State>;
