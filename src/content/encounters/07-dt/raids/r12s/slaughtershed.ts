import { type EncounterTriggers, callout } from "$src/content/api";

import { roleGroup } from "./party";
import { readR12sOptions } from "./settings";
import type { State } from "./state";

type Dodge = NonNullable<State["slaughterDodge"]>;
const dodges = new Map<string, Dodge>([
  ["B4CB", "right"],
  ["B4CD", "left"],
  ["B4CC", "knockbackNW"],
  ["B4CE", "knockbackNE"],
]);
const sequences: Readonly<Record<Dodge, string>> = {
  left: "global.leftThenRight",
  right: "global.rightThenLeft",
  knockbackNE: "slaughterKnockbackNEThenNW",
  knockbackNW: "slaughterKnockbackNWThenNE",
};
const followups = new Map<string, string>([
  ["B4D1", "global.goLeft"],
  ["B4D2", "global.goRight"],
  ["B4D0", "slaughterKnockbackNW"],
  ["B4CF", "slaughterKnockbackNE"],
]);
const isKnockback = (abilityId: string) => abilityId === "B4CC" || abilityId === "B4CE";

export const slaughtershedTriggers = [
  {
    id: "slaughtershed-dodge-collect",
    eventKind: "ActionEffect",
    match: {
      abilityId: ["B4CB", "B4CD", "B4CC", "B4CE"],
      source: "Lindwurm",
    },
    instance: (event) => event.abilityId,
    condition: ({ state }) => state.phase === "slaughtershed",
    guard: ({ state }) => state.phase === "slaughtershed",
    delayMs: ({ event, context }) =>
      isKnockback(event.abilityId) && readR12sOptions(context.options).uptimeKnockbackStrat
        ? 11500
        : 0,
    updateState: ({ event, state }) => {
      const dodge = dodges.get(event.abilityId);
      return dodge === undefined ? state : { ...state, slaughterDodge: dodge };
    },
    postRun: ({ event, context }) =>
      isKnockback(event.abilityId) && readR12sOptions(context.options).uptimeKnockbackStrat
        ? { alerts: [callout("global.knockback", { durationMs: 1800 })] }
        : undefined,
  },
  {
    id: "slaughtershed-dodge-sequence",
    eventKind: "ActionEffect",
    match: { abilityId: ["B4D4", "B4D5"], source: "Lindwurm" },
    instance: (event) => event.abilityId,
    condition: ({ state }) => state.slaughterDodge !== null,
    suppressMs: 1000,
    postRun: ({ state }) =>
      state.slaughterDodge === null
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout(sequences[state.slaughterDodge], { durationMs: 5500 })] },
  },
  {
    id: "slaughtershed-dodge-followup",
    eventKind: "ActionEffect",
    match: { abilityId: ["B4D1", "B4D2", "B4D0", "B4CF"], source: "Lindwurm" },
    instance: (event) => event.abilityId,
    condition: ({ state }) => state.slaughterDodge !== null,
    guard: ({ state }) => state.phase === "slaughtershed",
    delayMs: ({ event }) => (event.abilityId === "B4D0" || event.abilityId === "B4CF" ? 800 : 0),
    updateState: ({ state }) => ({ ...state, slaughterDodge: null }),
    postRun: ({ event }) => {
      const messageKey = followups.get(event.abilityId);
      return messageKey === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout(messageKey)] };
    },
  },
  {
    id: "slaughtershed-early-spots",
    eventKind: "ActionEffect",
    match: { abilityId: ["B4C6", "B4C3"], source: "Lindwurm" },
    suppressMs: 1000,
    postRun: ({ state }) =>
      state.doorboss.stackCorner === null
        ? { diagnostic: "insufficientEvidence" }
        : {
            alerts: [callout(`slaughterEarly${state.doorboss.stackCorner}`, { severity: "info" })],
          },
  },
  {
    id: "slaughtershed-markers",
    eventKind: "headMarker",
    match: { markerId: ["013D", "0177"] },
    condition: ({ event, world }) =>
      event.markerId !== "0177" || world.player.matches(event.targetId),
    instance: (event) => event.markerId,
    delayMs: 100,
    suppressMs: ({ event }) => (event.markerId === "0177" ? 1000 : 0),
    postRun: ({ event, state, world }) => {
      const self = world.player.matches(event.targetId);
      const spread = event.markerId === "0177";
      if (!spread && !self) {
        const group = roleGroup(world, event.targetId);
        if (group === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        if (!group) {
          return undefined;
        }
      }
      const stack = state.doorboss.stackCorner;
      let direction = stack;
      if (spread && stack !== null) {
        direction = stack === "NW" ? "NE" : "NW";
      }
      const suffix = `${direction === null ? "" : "Direction"}${state.slaughterDodge === null ? "" : "Dodge"}`;
      let action = spread ? "spread" : "stackOther";
      if (!spread && self) {
        action = "stackSelf";
      }
      return {
        alerts: [
          callout(`slaughterMarker${suffix}`, {
            durationMs: 6000,
            values: {
              action,
              player: event.target,
              direction: direction ?? "unknown",
              dodge: state.slaughterDodge ?? "unknown",
            },
          }),
        ],
      };
    },
  },
  {
    id: "slaughtershed-spots-cleanup",
    eventKind: "headMarker",
    match: { markerId: "013D" },
    delayMs: 200,
    postRun: ({ state }) => ({
      state: { ...state, doorboss: { ...state.doorboss, stackCorner: null } },
    }),
  },
  {
    id: "split-venomous-scourge",
    eventGroup: "splitScourge",
    events: {
      ActorControl: {
        match: { command: "8000000D", data0: ["1E01", "1E001"] },
        suppressMs: 9999000,
        instance: () => "heads",
        postRun: ({ world }) => {
          const role = world.player.role();
          return role === undefined
            ? { diagnostic: "insufficientEvidence" }
            : {
                alerts: [
                  callout(role === "tank" ? "splitHeadsTank" : "splitHeadsParty", {
                    severity: "info",
                    durationMs: 9000,
                  }),
                ],
              };
        },
      },
      ActionEffect: {
        match: { abilityId: "B4AB" },
        suppressMs: 9999000,
        instance: () => "venom",
        postRun: ({ world }) => {
          const role = world.player.role();
          return role === undefined
            ? { diagnostic: "insufficientEvidence" }
            : {
                alerts: [
                  callout(role === "tank" ? "venomHeadsTank" : "venomHeadsParty", {
                    durationMs: 2400,
                  }),
                ],
              };
        },
      },
    },
  },
] satisfies EncounterTriggers<State, { splitScourge: "ActorControl" | "ActionEffect" }>;
