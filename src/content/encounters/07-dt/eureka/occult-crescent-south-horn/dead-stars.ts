import {
  type Direction8,
  type EncounterTriggers,
  bearingRadians,
  beforeCastEnds,
  callout,
  direction8,
  directionMessageKey,
  responses,
} from "$src/content/api";

import { readSouthHornOptions } from "./settings";
import { oozeTriggers, starsCenter } from "./stars/ooze";
import { starsSnowballTriggers } from "./stars/snowball";
import { starTargetTriggers, starsTrio } from "./stars/targets";
import type { State } from "./state";

const combined = "Dead Stars";
const waymarks: Partial<Record<Direction8, string>> = { N: "A", SW: "2/3", SE: "C/D" };
const vengefulImpact = ["A5BD", "A5BE", "A5BF"] as const;
// The authored jumps land two seconds after the warning. Stop accepting landings before the hit.
const vengefulLandingWindowMs = 8000;

function vengefulWarning(direction: Direction8, options: Readonly<Record<string, string>>) {
  const strategy = readSouthHornOptions(options).deadStarsVengefulDirection;
  const appearance = { durationMs: 7500, severity: "info" } as const;
  if (strategy === "direction") {
    return callout(directionMessageKey(direction), appearance);
  }
  const waymark = waymarks[direction];
  return waymark !== undefined && strategy === "waymark"
    ? callout("vengefulWaymark", { ...appearance, values: { waymark } })
    : callout("vengefulCombined", {
        ...appearance,
        values: { waymark: waymark ?? "???", direction },
      });
}

export const deadStarsTriggers = [
  ...oozeTriggers,
  ...starsSnowballTriggers,
  ...starTargetTriggers,
  {
    id: "dead-stars-decisive-battle-and-aoes",
    eventKind: "StartsUsing",
    match: { source: "Phobos", abilityId: ["A5FC", "A5D9", "A5E5"] },
    response: responses.aoe(),
  },
  {
    id: "dead-stars-boss-tether",
    eventKind: "Tether",
    match: { id: "00F9" },
    condition: ({ world, event }) => world.player.matches(event.sourceId),
    postRun: ({ event }) => ({
      alerts: [
        callout("deadStarsTetheredBoss", { severity: "info", values: { boss: event.target } }),
      ],
    }),
  },
  {
    id: "dead-stars-three-body-problem",
    eventKind: "StartsUsing",
    match: { source: starsTrio, abilityId: "A5B5" },
    alert: callout("deadStarsOutOfHitbox", { severity: "info" }),
  },
  {
    id: "dead-stars-vengeful-start",
    eventKind: "ActionEffect",
    match: { source: starsTrio, abilityId: "A5BC" },
    suppressMs: 1000,
    updateState: ({ state, nowMs }) => ({ ...state, vengeful: { atMs: nowMs, first: null } }),
  },
  {
    id: "dead-stars-vengeful-landings",
    eventKind: "AbilityExtra",
    match: { id: "A5B4", dataFlag: 1 },
    postRun: ({ event, state, nowMs, context }) => {
      const wave = state.vengeful;
      if (
        wave === null ||
        nowMs - wave.atMs > vengefulLandingWindowMs ||
        wave.first?.actorId === event.sourceId ||
        event.x === "" ||
        event.y === ""
      ) {
        return undefined;
      }
      const first = wave.first;
      if (first === null) {
        return {
          state: {
            ...state,
            vengeful: { ...wave, first: { actorId: event.sourceId, x: event.x, y: event.y } },
          },
        };
      }
      const middle = { x: (first.x + event.x) / 2, y: (first.y + event.y) / 2 };
      const bearing = bearingRadians(starsCenter, middle);
      const next = { ...state, vengeful: null };
      if (bearing === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return { state: next, alerts: [vengefulWarning(direction8(bearing), context.options)] };
    },
  },
  {
    id: "dead-stars-vengeful-impact",
    eventKind: "ActionEffect",
    match: { source: starsTrio, abilityId: vengefulImpact },
    updateState: ({ state }) => ({ ...state, vengeful: null }),
  },
  {
    id: "dead-stars-delta-attack",
    eventKind: "StartsUsing",
    match: { source: "Phobos", abilityId: "A5FD" },
    response: responses.bigAoe({ durationMs: 7000 }),
  },
  {
    id: "dead-stars-fistfight",
    eventKind: "StartsUsing",
    match: { source: "Phobos", abilityId: "A5E7" },
    alert: callout("outOfMiddleGroups", { severity: "info" }),
  },
  {
    id: "dead-stars-fistfight-aoe",
    eventKind: "StartsUsing",
    match: { source: combined, abilityId: "A5E9" },
    suppressMs: 1000,
    delayMs: beforeCastEnds(5200),
    response: responses.bigAoe(),
  },
  {
    id: "dead-stars-collateral-damage",
    eventKind: "StartsUsing",
    match: { source: combined, abilityId: "A5ED" },
    alert: callout("jetsThenSpread", { severity: "info" }),
  },
  {
    id: "dead-stars-collateral-damage-spread",
    eventKind: "StartsUsing",
    match: { source: combined, abilityId: "A5ED" },
    delayMs: ({ event }) => event.castTimeMs + 2000,
    alert: callout("global.spread"),
  },
] satisfies EncounterTriggers<State>;
