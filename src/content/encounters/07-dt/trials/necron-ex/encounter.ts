import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

import { reapingTriggers } from "./reaping";
import { specterTriggers } from "./specters";
import type { State } from "./state";

const encounter = defineEncounter({
  id: "dt-trial-necron-ex",
  zoneId: "510",
  initialState: (): State => ({
    mementoCasts: 0,
    reapingCasts: 0,
    reapingDirections: [],
    grandCrossTargets: [],
    specterCasts: 0,
    specterRows: [],
    circleCasts: 0,
    cropActors: {},
    cropOrder: [],
    macabreTowers: 0,
  }),
  triggers: [
    {
      id: "blue-shockwave",
      eventKind: "headMarker",
      match: { markerId: "0267" },
      condition: ({ world, event }) =>
        world.player.matches(event.data0) || world.player.isRole("tank"),
      alert: callout("global.tankBuster", { severity: "info" }),
    },
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["AE06", "AE1F"] },
      response: responses.aoe(),
    },
    {
      id: "fear-of-death-bait",
      eventKind: "StartsUsing",
      match: { abilityId: "AE06" },
      delayMs: beforeCastEnds(2000),
      alert: callout("baitHand", { severity: "info" }),
    },
    {
      id: "cold-grip",
      eventKind: "StartsUsing",
      match: { abilityId: ["AE09", "AE0A"] },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "AE0A" ? "middleThenEast" : "middleThenWest", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "memento-mori",
      eventKind: "StartsUsing",
      match: { abilityId: ["AE15", "AE16"] },
      postRun: ({ state, event }) => {
        const mementoCasts = state.mementoCasts + 1;
        const next = { ...state, mementoCasts };
        if (mementoCasts === 2) {
          return { state: next };
        }
        const key = event.abilityId === "AE15" ? "lightWest" : "lightEast";
        return { state: next, alerts: [callout(key, { severity: "info" })] };
      },
    },
    {
      id: "ends-embrace",
      eventKind: "headMarker",
      match: { markerId: "0266" },
      condition: isYou,
      alert: callout("dropHand", { severity: "info" }),
    },
    {
      id: "large-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["AE18", "AE24"] },
      response: responses.bigAoe(),
    },
    {
      id: "grand-cross-bait",
      eventKind: "ActionEffect",
      match: { abilityId: "AE18" },
      suppressMs: 1000,
      alert: callout("global.baitPuddles", { severity: "info" }),
    },
    {
      id: "grand-cross-bait-end",
      eventKind: "ActionEffect",
      match: { abilityId: "AE18" },
      delayMs: 26500,
      suppressMs: 1000,
      alert: callout("baitThenIntercards", { severity: "info" }),
    },
    {
      id: "grand-cross-assignment",
      eventKind: "headMarker",
      match: { markerId: "0263" },
      postRun: ({ state, event, world }) => {
        const targets = state.grandCrossTargets;
        if (targets.includes(event.targetId)) {
          return {};
        }
        const grandCrossTargets = [...targets, event.targetId];
        if (grandCrossTargets.length < 4) {
          return { state: { ...state, grandCrossTargets } };
        }
        const spread = grandCrossTargets.some((id) => world.player.matches(id));
        return {
          state: { ...state, grandCrossTargets: [] },
          alerts: [callout(spread ? "global.spread" : "global.getTowers", { severity: "info" })],
        };
      },
    },
    {
      id: "cleanse-slow",
      eventKind: "GainsEffect",
      match: { effectId: "D88" },
      condition: isYou,
      alert: callout("cleanseSlow", { severity: "info" }),
    },
    {
      id: "ends-embrace-bait",
      eventKind: "ActionEffect",
      match: { abilityId: "AE36" },
      condition: isYou,
      alert: callout("baitThenDodge", { severity: "info" }),
    },
    {
      id: "mass-macabre",
      eventKind: "StartsUsing",
      match: { abilityId: "AE33" },
      alert: callout("towerPreposition", { severity: "info" }),
    },
    {
      id: "mass-macabre-counter",
      eventKind: "ActionEffect",
      match: { abilityId: "AF13" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, macabreTowers: state.macabreTowers + 1 }),
    },
    {
      id: "mass-macabre-next",
      eventKind: "ActionEffect",
      match: { abilityId: "AF13" },
      condition: (context) => isYou(context) && context.state.macabreTowers < 4,
      delayMs: 4000,
      guard: ({ state, world }) => state.macabreTowers < 2 || !world.player.isRole("tank"),
      alert: callout("soakNextTower"),
    },
    ...reapingTriggers,
    ...specterTriggers,
  ],
} satisfies EncounterDefinition<State>);

export { encounter };
