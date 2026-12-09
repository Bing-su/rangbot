import { callout, isYou, onCast, responses } from "$src/content/api";
import type { Triggers } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/settings";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";

import { secondHitFromMs } from "./runes";

const magitaur = "Magitaur";
const luminousLance = "Luminous Lance";
const canisterCasts = ["A25A", "A25B"] as const;

function daggerPattern(y: number) {
  if ((y > -691 && y < -688) || (y > -643 && y < -640)) {
    return "letters";
  }
  if ((y > -660 && y < -657) || (y > -707 && y < -704)) {
    return "numbers";
  }
  return undefined;
}

const lanceLights = new Map<number, string>([
  [1, "lanceNortheastOff"],
  [4, "lanceNortheastOn"],
  [5, "lanceSouthOff"],
  [8, "lanceSouthOn"],
  [9, "lanceNorthwestOff"],
  [12, "magitaurOut"],
]);

export function initialLancelight(): State["lancelight"] {
  return { pulses: 0, holyIvHits: 0 };
}

export const magitaurTriggers: Triggers = [
  onCast("magitaur-unsealed-aura", { source: magitaur, abilityId: "A264" }, responses.aoe()),
  {
    id: "magitaur-auto-attack-bait",
    eventKind: "ActionEffect",
    match: { source: magitaur, abilityId: ["A241", "A242"] },
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "A241" ? "magitaurTanksNear" : "magitaurTanksFar")],
    }),
  },
  {
    id: "magitaur-dagger-formation",
    eventKind: "StartsUsingExtra",
    match: { id: "A261" },
    condition: ({ event }) => daggerPattern(event.y) !== undefined,
    suppressMs: 1000,
    postRun: ({ event, context }) => {
      const letters = daggerPattern(event.y) === "letters";
      if (context.options.magitaurDaggers === "bap") {
        return {
          alerts: [
            callout(letters ? "daggersStartLetters" : "daggersStartNumbers", { severity: "info" }),
          ],
        };
      }
      return {
        alerts: [
          letters
            ? callout("daggersFlipped", { severity: "info", speechKey: "daggersFlippedSpeech" })
            : callout("daggersY", { severity: "info" }),
        ],
      };
    },
  },
  {
    id: "magitaur-critical-blow",
    eventKind: "StartsUsing",
    match: { source: magitaur, abilityId: ["A247", "A24B"] },
    postRun: ({ event, state, nowMs }) => {
      if (event.abilityId === "A247") {
        return { alerts: [callout("magitaurOut")] };
      }
      const rune = state.rune;
      if (
        rune !== null &&
        rune.anticipatedLanceblow &&
        nowMs - rune.startedAtMs < secondHitFromMs
      ) {
        return { state: { ...state, rune: { ...rune, anticipatedLanceblow: false } } };
      }
      return { alerts: [callout("magitaurIn")] };
    },
  },
  {
    id: "magitaur-forked-fury",
    eventKind: "StartsUsing",
    match: { source: magitaur, abilityId: "A265" },
    postRun: ({ world }) => {
      const role = world.player.role();
      if (role === undefined) {
        return { alerts: [callout("magitaurFury")] };
      }
      const key = role === "tank" ? "magitaurFuryTank" : "magitaurFuryParty";
      return { alerts: [callout(key)] };
    },
  },
  {
    id: "magitaur-canister-color",
    eventKind: "StartsUsing",
    match: { source: magitaur, abilityId: canisterCasts },
    postRun: ({ event }) => ({
      alerts: [
        callout(event.abilityId === "A25A" ? "magitaurYellowCanisters" : "magitaurBlueCanisters", {
          severity: "info",
        }),
      ],
    }),
  },
  {
    id: "magitaur-canister-raidwide",
    eventKind: "StartsUsing",
    match: { source: magitaur, abilityId: canisterCasts },
    delayMs: ({ event }) => Math.max(0, event.castTimeMs - 5000),
    response: responses.aoe(),
  },
  {
    id: "magitaur-staff-line-stack",
    eventKind: "ActionEffect",
    match: { source: magitaur, abilityId: "A25E" },
    delayMs: 8500,
    suppressMs: 1000,
    alert: callout("magitaurStaffLineStack"),
  },
  {
    id: "magitaur-room-seal",
    eventKind: "SystemLogMessage",
    match: { id: "7DC", param1: "1453" },
    updateState: ({ state }) => ({ ...state, lancelight: initialLancelight() }),
  },
  {
    id: "magitaur-holy-lance",
    eventKind: "ActionExecution",
    match: { source: magitaur, abilityId: "A255" },
    suppressMs: 1000,
    updateState: ({ state }) => ({ ...state, lancelight: initialLancelight() }),
  },
  {
    id: "magitaur-lancepoint-prey",
    eventKind: "GainsEffect",
    match: { effectId: "10F2" },
    condition: isYou,
    suppressMs: 34000,
    postRun: ({ event }) => {
      const durationMs = event.durationMs;
      let key = "lanceStackLong";
      if (durationMs < 18000) {
        key = "lanceStackShort";
      } else if (durationMs < 26000) {
        key = "lanceStackMedium";
      }
      return { alerts: [callout(key, { severity: "info", durationMs })] };
    },
  },
  {
    id: "magitaur-holy-iv",
    eventKind: "ActionExecution",
    match: { source: [magitaur, luminousLance], abilityId: "A257" },
    suppressMs: 1000,
    condition: ({ state }) => state.lancelight.holyIvHits < 3,
    updateState: ({ state }) => {
      const holyIvHits = state.lancelight.holyIvHits + 1;
      // Holy IV coincides with pulses 3, 7 and 11. The paired pulse can still arrive.
      const confirmedPreviousPulses = holyIvHits * 4 - 2;
      const pulses = Math.max(state.lancelight.pulses, confirmedPreviousPulses);
      return { ...state, lancelight: { pulses, holyIvHits } };
    },
  },
  {
    id: "magitaur-lancelight",
    eventKind: "ActionExecution",
    match: { source: luminousLance, abilityId: "A256" },
    condition: ({ state }) => state.lancelight.pulses < 12,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const pulses = state.lancelight.pulses + 1;
      const key = lanceLights.get(pulses);
      return {
        state: { ...state, lancelight: { ...state.lancelight, pulses } },
        alerts:
          key === undefined ? [] : [callout(key, { severity: pulses === 12 ? "alert" : "info" })],
      };
    },
  },
];
