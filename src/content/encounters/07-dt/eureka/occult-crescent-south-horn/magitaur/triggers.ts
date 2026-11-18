import { type EncounterTriggers, callout, isYou, responses } from "$src/content/api";
import { readSouthHornOptions } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/settings";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";

import { secondHitFromMs } from "./runes";

const magitaur = "Magitaur";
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

const lanceLights: Partial<Record<number, string>> = {
  1: "lanceNortheastOff",
  4: "lanceNortheastOn",
  5: "lanceSouthOff",
  8: "lanceSouthOn",
  9: "lanceNorthwestOff",
  12: "magitaurOut",
};

export const magitaurTriggers: EncounterTriggers<State> = [
  {
    id: "magitaur-unsealed-aura",
    eventKind: "StartsUsing",
    match: { source: magitaur, abilityId: "A264" },
    response: responses.aoe(),
  },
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
      if (readSouthHornOptions(context.options).magitaurDaggers === "bap") {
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
    id: "magitaur-holy-lance",
    eventKind: "ActionEffect",
    match: { source: magitaur, abilityId: "A255" },
    suppressMs: 1000,
    updateState: ({ state, nowMs }) => ({ ...state, holyLanceAtMs: nowMs }),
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
    id: "magitaur-lancelight",
    eventKind: "ActionEffect",
    match: { source: "Luminous Lance", abilityId: "A256" },
    condition: ({ state }) => state.holyLanceAtMs !== null,
    suppressMs: 1000,
    postRun: ({ state, nowMs }) => {
      if (state.holyLanceAtMs === null) {
        return undefined;
      }
      // The twelve animations start at +14.1s and occur two seconds apart.
      // Derive the square from the observed Holy Lance so a missing pulse can't shift the prompts.
      const pulse = 1 + Math.round((nowMs - state.holyLanceAtMs - 14100) / 2000);
      const key = lanceLights[pulse];
      return key === undefined
        ? undefined
        : { alerts: [callout(key, { severity: pulse === 12 ? "alert" : "info" })] };
    },
  },
];
