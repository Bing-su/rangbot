import {
  type EncounterTriggers,
  callout,
  direction8,
  directions8,
  headingBearingRadians,
  isYou,
  rotate16,
} from "$src/content/api";

import { chaos, endKefkaPhase, inP3, kefka } from "./phase";
import type { State } from "./state";

const markers = ["0150", "0151", "0152", "0153", "01B5", "01B6", "01B7", "01B8"] as const;

export const blasterTriggers: EncounterTriggers<State> = [
  {
    id: "umbra-smash-early",
    eventKind: "ActionEffect",
    match: { source: chaos, abilityId: ["BAFD", "BAFE"] },
    condition: inP3,
    delayMs: 10000,
    suppressMs: 100000,
    task: { cancelOn: endKefkaPhase },
    alert: callout("umbraBaitJump", { severity: "info" }),
  },
  {
    id: "umbra-smash-jump-anchor",
    eventKind: "StartsUsing",
    match: { source: chaos, abilityId: "BB00" },
    condition: ({ state }) => inP3({ state }) && !state.blaster.jumpSeen,
    updateState: ({ state }) => ({
      ...state,
      blaster: { ...state.blaster, jumpSeen: true },
    }),
  },
  {
    id: "ultima-blaster-rotation",
    eventKind: "AbilityExtra",
    match: { id: "BAE3" },
    condition: ({ state }) =>
      inP3({ state }) &&
      state.blaster.jumpSeen &&
      state.blaster.first !== "unresolved" &&
      state.blaster.rotation === null,
    suppressMs: 1000,
    postRun: ({ state, event }) => {
      const { first } = state.blaster;
      const dir = direction8(headingBearingRadians(event.heading));
      // The pulse carries no ordinal. After the opener, two adjacent headings establish the route.
      if (first === null) {
        return { state: { ...state, blaster: { ...state.blaster, first: dir } } };
      }
      if (first === "unresolved" || first === dir) {
        return undefined;
      }
      const step = (directions8.indexOf(dir) - directions8.indexOf(first) + 8) % 8;
      if (step !== 1 && step !== 7) {
        return { state: { ...state, blaster: { ...state.blaster, first: "unresolved" } } };
      }
      // The source calls the players' route, which rotates opposite the blaster headings.
      const rotation = step === 7 ? "clockwise" : "counterclockwise";
      return {
        state: { ...state, blaster: { ...state.blaster, rotation } },
        alerts: [
          callout(`ultimaBlaster.${rotation}`, {
            severity: "info",
            durationMs: 10000,
            values: { first },
          }),
        ],
      };
    },
  },
  {
    id: "ultima-blaster-number",
    eventKind: "headMarker",
    match: { markerId: markers },
    condition: (context) => inP3(context) && isYou(context),
    postRun: ({ state, event }) => {
      const index = markers.findIndex((id) => id === event.markerId);
      if (index < 0) {
        return undefined;
      }
      const number = index + 1;
      const { first, rotation } = state.blaster;
      const options = { severity: "info", durationMs: 12000 } as const;
      if (first === null || first === "unresolved" || rotation === null) {
        return { alerts: [callout("ultimaBlasterNumber", { ...options, values: { number } })] };
      }
      const turn = index * 2 + 1;
      const dir = rotate16(first, rotation === "clockwise" ? turn : -turn);
      return {
        alerts: [callout("ultimaBlasterNumberDirection", { ...options, values: { number, dir } })],
      };
    },
  },
  {
    id: "slap-happy",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: ["BAE6", "BAE7"] },
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "BAE6" ? "slapHappyRight" : "slapHappyLeft")],
    }),
  },
  {
    id: "damning-edict",
    eventKind: "StartsUsing",
    match: { source: chaos, abilityId: "BB01" },
    alert: callout("damningEdictBehindChaos", { severity: "info" }),
  },
];
