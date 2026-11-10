import { type EncounterDefinition, callout, isYou, responses } from "$src/content/api";

import { batTriggers } from "./bats";
import { halfMoonTriggers } from "./half-moon";
import { type State, initialState } from "./state";

function flailDirection(x: number, y: number): string {
  if (x === 100 && y === 100) {
    return "unknown";
  }
  const index = Math.round(2 - (2 * (Math.PI / 4 + Math.atan2(x - 100, y - 100))) / Math.PI) % 4;
  return ["NE", "SE", "SW", "NW"][index] ?? "unknown";
}

export const encounter = {
  id: "dt-raid-r9s",
  zoneId: "529",
  initialState,
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "killer-voice",
      eventKind: "StartsUsing",
      match: { abilityId: "B384", source: "Vamp Fatale" },
      response: responses.aoe(),
    },
    {
      id: "satisfied-counter",
      eventKind: "GainsEffect",
      match: { effectId: "1277" },
      updateState: ({ event, state }) => ({
        ...state,
        satisfiedCount: Number.parseInt(event.count, 16),
      }),
    },
    {
      id: "headmarker-tankbuster",
      eventKind: "headMarker",
      match: { markerId: "01D4" },
      condition: isYou,
      postRun: ({ state }) => ({
        alerts: [callout(state.satisfiedCount >= 8 ? "bigTankCleave" : "tankCleave")],
      }),
    },
    {
      id: "vamp-stomp",
      eventKind: "StartsUsing",
      match: { abilityId: "B34A", source: "Vamp Fatale" },
      alert: callout("out"),
    },
    {
      id: "headmarker-party-multi-stack",
      eventKind: "headMarker",
      match: { markerId: "0131" },
      response: responses.stack(),
    },
    ...batTriggers,
    {
      id: "sadistic-screech",
      eventKind: "StartsUsing",
      match: { abilityId: "B333", source: "Vamp Fatale" },
      response: responses.bigAoe(),
    },
    ...halfMoonTriggers,
    {
      id: "crowd-kill",
      eventKind: "StartsUsing",
      match: { abilityId: "B33E", source: "Vamp Fatale" },
      response: responses.bigAoe(),
    },
    {
      id: "insatiable-thirst",
      eventKind: "StartsUsing",
      match: { abilityId: "B344", source: "Vamp Fatale" },
      response: responses.bigAoe(),
    },
    {
      id: "finale-fatale-small",
      eventKind: "StartsUsing",
      match: { abilityId: "B340", source: "Vamp Fatale" },
      response: responses.aoe(),
    },
    {
      id: "finale-fatale-big",
      eventKind: "StartsUsing",
      match: { abilityId: "B341", source: "Vamp Fatale" },
      response: responses.bigAoe(),
    },
    {
      id: "headmarker-aetherletting",
      eventKind: "headMarker",
      match: { markerId: "028C" },
      condition: isYou,
      alert: callout("aetherlettingOnYou", { severity: "info" }),
    },
    {
      id: "plummet",
      eventKind: "StartsUsingExtra",
      match: { id: "B38B" },
      postRun: ({ event, state }) => {
        const first = state.flails[0];
        if (first === undefined) {
          return { state: { ...state, flails: [{ x: event.x, y: event.y }] } };
        }
        return {
          state: { ...state, flails: [] },
          alerts: [
            callout("flails", {
              severity: "info",
              values: {
                first: flailDirection(first.x, first.y),
                second: flailDirection(event.x, event.y),
                distance1: Math.abs(first.y - 100) < 10 ? "near" : "far",
                distance2: Math.abs(event.y - 100) < 10 ? "near" : "far",
              },
            }),
          ],
        };
      },
    },
    {
      id: "hell-awaits-gain",
      eventKind: "GainsEffect",
      match: { effectId: "127A" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, hasHellAwaits: true }),
    },
    {
      id: "hell-awaits-expiry",
      eventKind: "GainsEffect",
      match: { effectId: "127A" },
      condition: isYou,
      // The actual loss arrives after the third cast; match the source's early cutoff.
      delayMs: 13000,
      postRun: ({ state }) => ({ state: { ...state, hasHellAwaits: false } }),
    },
    {
      id: "ultrasonic-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "B39C", source: "Vamp Fatale" },
      postRun: ({ state }) => ({
        alerts: [
          callout(state.hasHellAwaits ? "avoidRolePositions" : "rolePositions", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "ultrasonic-amp",
      eventKind: "StartsUsing",
      match: { abilityId: "B39D", source: "Vamp Fatale" },
      postRun: ({ state }) => ({
        alerts: [callout(state.hasHellAwaits ? "avoidStack" : "stack", { severity: "info" })],
      }),
    },
    {
      id: "undead-deathmatch",
      eventKind: "StartsUsing",
      match: { abilityId: "B3A0", source: "Vamp Fatale" },
      alert: callout("getTowers"),
    },
  ],
} satisfies EncounterDefinition<State>;
