import {
  type EncounterTriggers,
  type RuleContext,
  beforeEffectExpires,
  callout,
} from "$src/content/api";

import { endKefkaPhase, inP1 } from "./phase";
import type { State, TrapWave } from "./state";

function trapWave(durationMs: number): TrapWave {
  if (durationMs < 6000) {
    return "first";
  }
  return durationMs > 67000 ? "second" : "third";
}

function targets(state: State, world: RuleContext["world"], wave: TrapWave) {
  const recipients = Object.entries(state.traps).filter(([, trap]) => trap.wave === wave);
  const local = recipients.some(([id]) => world.player.matches(id));
  const names = recipients.filter(([id]) => !world.player.matches(id)).map(([, { name }]) => name);
  return { local, names, present: recipients.length > 0 };
}

function trapSpeech(tether: State["image"]["tether"], wave: TrapWave) {
  if (wave !== "third") {
    return "trapKnockback";
  }
  if (tether === "idyllic") {
    return "trapSleep";
  }
  return tether === "indulgent" ? "trapConfuse" : "trapDebuffs";
}

function recipientKey(local: boolean, others: readonly string[]) {
  if (!local) {
    return "trapOthers";
  }
  return others.length === 0 ? "trapSelf" : "trapSelfAndOthers";
}

export const trapTriggers: EncounterTriggers<State> = [
  {
    id: "double-trouble-targets",
    eventKind: "GainsEffect",
    match: { effectId: "13D6" },
    condition: inP1,
    updateState: ({ state, event }) => ({
      ...state,
      traps: {
        ...state.traps,
        [event.targetId]: { name: event.target, wave: trapWave(event.durationMs) },
      },
    }),
  },
  {
    id: "double-trouble-target-removed",
    eventKind: "LosesEffect",
    match: { effectId: "13D6" },
    updateState: ({ state, event }) => {
      const { [event.targetId]: _removed, ...traps } = state.traps;
      return { ...state, traps };
    },
  },
  {
    id: "double-trouble-knockback",
    eventKind: "GainsEffect",
    match: { effectId: "13D6" },
    condition: inP1,
    suppressMs: 1000,
    delayMs: beforeEffectExpires(3900),
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event, world }) => {
      const wave = trapWave(event.durationMs);
      const { local, names, present } = targets(state, world, wave);
      if (!present) {
        return undefined;
      }
      const action = trapSpeech(state.image.tether, wave);
      const recipient = recipientKey(local, names);
      return {
        alerts: [
          callout(action === "trapKnockback" ? recipient : recipient + "Effect", {
            severity: local ? "alert" : "info",
            durationMs: 3900,
            values: { players: names.join(", "), action },
          }),
        ],
      };
    },
  },
  {
    id: "double-trouble-preview",
    eventKind: "GainsEffect",
    match: { effectId: "13D6" },
    condition: ({ state, event }) =>
      inP1({ state }) &&
      (event.durationMs >= 67000 || (event.durationMs >= 48000 && event.durationMs <= 50000)),
    suppressMs: 1000,
    delayMs: 300,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event, world }) => {
      const { local, names, present } = targets(state, world, trapWave(event.durationMs));
      if (!present) {
        return undefined;
      }
      return {
        alerts: [
          callout(recipientKey(local, names) + "Effect", {
            severity: "info",
            values: { players: names.join(", "), action: "trapLater" },
          }),
        ],
      };
    },
  },
];
