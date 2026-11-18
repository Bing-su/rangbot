import {
  type EncounterTriggers,
  callout,
  direction8,
  headingBearingRadians,
  isYou,
  responses,
  rotate8,
} from "$src/content/api";

import type { Element, State } from "./state";

const fatebreaker = "Fatebreaker";
const image = "Fatebreaker's Image";
const tankBuster = responses.tankBuster();

export const fatebreakerTriggers = [
  {
    id: "cyclonic-break-fire",
    eventKind: "StartsUsing",
    match: { source: [fatebreaker, image], abilityId: ["9CD0", "9D89"] },
    alert: callout("clockPairs", { durationMs: 8000 }),
  },
  {
    id: "cyclonic-break-lightning",
    eventKind: "StartsUsing",
    match: { source: [fatebreaker, image], abilityId: ["9CD4", "9D8A"] },
    alert: callout("clockSpread", { durationMs: 8000 }),
  },
  {
    id: "powder-mark-trail",
    eventKind: "StartsUsing",
    match: { source: fatebreaker, abilityId: "9CE8" },
    postRun: (context) =>
      context.world.player.isRole("tank") && !isYou(context)
        ? { alerts: [callout("tankSwap", { severity: "alarm" })] }
        : tankBuster.evaluate(context),
  },
  {
    id: "utopian-sky",
    eventKind: "StartsUsing",
    match: { abilityId: ["9CDA", "9CDB"] },
    updateState: ({ state, event }) => ({
      ...state,
      utopian: event.abilityId === "9CDA" ? "stacks" : "spread",
    }),
  },
  {
    id: "conceal-clone-placement",
    eventKind: "ActorSetPos",
    condition: ({ state, event }) => state.placements !== null && event.id.startsWith("4"),
    updateState: ({ event, state, world }) => {
      const actor = world.actor(event.id).reference;
      if (actor === null) {
        return state;
      }
      return {
        ...state,
        placements: {
          ...state.placements,
          [event.id]: { facing: direction8(headingBearingRadians(event.heading)), actor },
        },
      };
    },
  },
  {
    id: "conceal-safe",
    eventKind: "ActorControlExtra",
    match: { category: "003F", param1: "4" },
    postRun: ({ event, state, world }) => {
      if (state.utopian === null || state.placements === null) {
        return undefined;
      }
      const placement = state.placements[event.id];
      if (placement === undefined || !world.actor(event.id).matchesReference(placement.actor)) {
        return undefined;
      }
      const opposite = rotate8(placement.facing, 4);
      const concealSafe = state.concealSafe.filter(
        (dir) => dir !== placement.facing && dir !== opposite,
      );
      const [first, second, third] = concealSafe;
      if (first === undefined || second === undefined || third !== undefined) {
        return { state: { ...state, concealSafe } };
      }
      return {
        state: { ...state, placements: null, concealSafe },
        alerts: [
          callout("concealSafe", {
            durationMs: 8000,
            values: {
              first,
              second,
              followup: state.utopian,
            },
          }),
        ],
      };
    },
  },
  {
    id: "burnished-glory",
    eventKind: "StartsUsing",
    match: { source: fatebreaker, abilityId: "9CEA" },
    alert: callout("bleedAoe", { severity: "info" }),
    updateState: ({ state }) => ({
      ...state,
      faithTethers: state.faithTethers ?? [],
      placements: null,
    }),
  },
  {
    id: "burnt-strike-fire",
    eventKind: "StartsUsing",
    match: { source: fatebreaker, abilityId: "9CC1" },
    alert: callout("lineThenKnockback", { durationMs: 8000 }),
  },
  {
    id: "burnt-strike-lightning",
    eventKind: "StartsUsing",
    match: { source: fatebreaker, abilityId: "9CC5" },
    alert: callout("lineThenOut", { durationMs: 8000 }),
  },
  {
    id: "turn-of-the-heavens-fire",
    eventKind: "StartsUsing",
    match: { source: image, abilityId: "9CD6" },
    alert: callout("lightningSafe", { severity: "info", durationMs: 10000 }),
  },
  {
    id: "turn-of-the-heavens-lightning",
    eventKind: "StartsUsing",
    match: { source: image, abilityId: "9CD7" },
    alert: callout("fireSafe", { severity: "info", durationMs: 10000 }),
  },
  {
    id: "fall-of-faith",
    eventKind: "Tether",
    match: { source: [fatebreaker, image], id: ["00F9", "011F"] },
    postRun: ({ state, event, world }) => {
      const tethers = state.faithTethers;
      if (tethers === null || tethers.length >= 4) {
        return undefined;
      }
      const id = event.sourceId + "/" + event.targetId + "/" + event.id;
      if (tethers.some((tether) => tether.id === id)) {
        return undefined;
      }
      const element: Element = event.id === "00F9" ? "fire" : "lightning";
      const faithTethers = [...tethers, { id, element }];
      const [first, second, third, fourth] = faithTethers;
      if (
        first !== undefined &&
        second !== undefined &&
        third !== undefined &&
        fourth !== undefined
      ) {
        return {
          state: { ...state, faithTethers },
          alerts: [
            callout("faithOrder", {
              severity: "info",
              durationMs: 12200,
              values: {
                first: first.element,
                second: second.element,
                third: third.element,
                fourth: fourth.element,
              },
            }),
          ],
        };
      }
      const local = world.player.matches(event.targetId);
      return {
        state: { ...state, faithTethers },
        alerts: [
          callout(local ? "faithOnYou" : "faithOnPlayer", {
            severity: local ? "alert" : "info",
            values: { number: faithTethers.length, element, target: event.target },
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;
