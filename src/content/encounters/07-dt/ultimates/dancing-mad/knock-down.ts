import { type EncounterTriggers, type RuleContext, callout } from "$src/content/api";

import { chaos, exdeath, inP3, kefka } from "./phase";
import type { State } from "./state";

type World = RuleContext["world"];

function stackRole(world: World, target: string | null): boolean | undefined {
  if (target === null) {
    return undefined;
  }
  if (world.player.matches(target)) {
    return true;
  }
  const theirs = world.actor(target).role();
  const mine = world.player.role();
  return theirs === undefined || mine === undefined
    ? undefined
    : (theirs === "dps") === (mine === "dps");
}

export const knockDownTriggers: EncounterTriggers<State> = [
  {
    id: "knock-down-mark",
    eventKind: "headMarker",
    match: { markerId: "00A1" },
    condition: inP3,
    suppressMs: 1000,
    postRun: ({ state, world, event }) => {
      const target = world.actor(event.targetId).id;
      if (target === undefined) {
        return undefined;
      }
      const stack = stackRole(world, target);
      const next = { ...state, knockDown: { ...state.knockDown, target } };
      if (state.knockDown.secondStack) {
        const known = stack === true ? "knockDownStackMiddle" : "global.getTowers";
        const key = stack === undefined ? "knockDownCheck" : known;
        return { state: next, alerts: [callout(key)] };
      }
      const assigned = stack === true ? "stack" : "towers";
      const followup = stack === undefined ? "check" : assigned;
      return {
        state: next,
        alerts: [
          callout("knockDownPuddle", { severity: "info", durationMs: 2600, values: { followup } }),
        ],
      };
    },
  },
  {
    id: "knock-down-puddles",
    eventKind: "StartsUsing",
    match: { source: [exdeath, kefka], abilityId: "BB0D" },
    condition: inP3,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      if (!state.knockDown.firstPuddleSeen) {
        return { state: { ...state, knockDown: { ...state.knockDown, firstPuddleSeen: true } } };
      }
      const stack = stackRole(world, state.knockDown.target);
      if (stack === undefined) {
        return undefined;
      }
      return {
        alerts: [
          callout(stack ? "knockDownStackThenTowers" : "knockDownTowersThenStack", {
            durationMs: 2800,
          }),
        ],
      };
    },
  },
  {
    id: "knock-down-first-impact",
    eventKind: "ActionEffect",
    match: { source: chaos, abilityId: "BB02" },
    condition: ({ state }) => inP3({ state }) && !state.knockDown.secondStack,
    updateState: ({ state }) => ({
      ...state,
      knockDown: { ...state.knockDown, secondStack: true },
    }),
  },
  {
    id: "knock-down-blizzard",
    eventKind: "StartsUsing",
    match: { source: exdeath, abilityId: "BB11" },
    condition: inP3,
    postRun: ({ state, world, event }) => ({
      state: { ...state, knockDown: { ...state.knockDown, blizzardStarted: true } },
      alerts:
        stackRole(world, state.knockDown.target) === true
          ? []
          : [callout("knockDownKeepMoving", { severity: "info", durationMs: event.castTimeMs })],
    }),
  },
  {
    id: "knock-down-stack-move",
    eventKind: "ActionEffect",
    match: { source: chaos, abilityId: "BB03" },
    condition: ({ state, world }) =>
      inP3({ state }) &&
      state.knockDown.blizzardStarted &&
      stackRole(world, state.knockDown.target) === true,
    suppressMs: 1000,
    alert: callout("knockDownKeepMoving", { severity: "info", durationMs: 3200 }),
  },
];
