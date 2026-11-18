import { type EncounterTriggers, beforeCastEnds, callout, responses } from "$src/content/api";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";

import { cometeorTriggers } from "./cometeor";
import { platform, statueCorner, tablet, tabletPositionTriggers } from "./positions";
import { tabletRotation } from "./rotation";
import { initialTabletState } from "./state";

const gravityCasts = ["A2EA", "AA01"] as const;

export const tabletTriggers = [
  {
    id: "tablet-room-seal",
    eventKind: "SystemLogMessage",
    match: { id: "7DC", param1: "1450" },
    condition: ({ state }) => state.tablet.rotation === null,
    updateState: ({ state }) => ({ ...state, tablet: { ...initialTabletState(), rotation: 0 } }),
  },
  {
    id: "tablet-demonic-dark",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: "A306" },
    response: responses.bigAoe(),
  },
  {
    id: "tablet-ray-out",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: ["A2F3", "A2F6"] },
    alert: callout("global.getOut"),
  },
  {
    id: "tablet-ray-in",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: ["A2F4", "A2F7"] },
    alert: callout("tabletMovement.inKnockback"),
  },
  {
    id: "tablet-knockback-reminder",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: ["A2F4", "A2F7", "A2E5", "AA01"] },
    delayMs: beforeCastEnds(6000),
    response: responses.knockback(),
  },
  {
    id: "tablet-occult-chisel",
    eventKind: "headMarker",
    match: { markerId: "01F1" },
    condition: ({ event, state }) =>
      Object.keys(state.tablet.chisel).length < 3 &&
      !Object.hasOwn(state.tablet.chisel, event.targetId),
    postRun: ({ event, state, world }) => {
      const chisel = { ...state.tablet.chisel, [event.targetId]: event.target };
      const next = { ...state, tablet: { ...state.tablet, chisel } };
      const [first, second, third] = Object.values(chisel);
      if (first === undefined || second === undefined || third === undefined) {
        return { state: next };
      }
      return {
        state: next,
        alerts: [
          Object.keys(chisel).some((id) => world.player.matches(id))
            ? callout("global.tankBusterOnYou")
            : callout("chiselTargets", { severity: "info", values: { first, second, third } }),
        ],
      };
    },
  },
  {
    id: "tablet-chisel-resolved",
    eventKind: "ActionEffect",
    match: { source: tablet, abilityId: "A308" },
    updateState: ({ state }) => ({ ...state, tablet: { ...state.tablet, chisel: {} } }),
  },
  tabletRotation,
  ...cometeorTriggers,
  ...tabletPositionTriggers,
  {
    id: "tablet-add-summon",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: "A30D" },
    alert: callout("addPositionsOut", { severity: "info" }),
  },
  {
    id: "tablet-gravity-towers-collect",
    eventKind: "StartsUsingExtra",
    match: { id: "A2F1" },
    suppressMs: 1000,
    updateState: ({ event, state }) => ({
      ...state,
      tablet: { ...state.tablet, towers: platform(event.y) },
    }),
  },
  {
    id: "tablet-gravity-towers-side",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: gravityCasts },
    postRun: ({ event, state }) => {
      const near = event.abilityId === "A2EA";
      const direction = state.tablet.towers;
      if (direction === null) {
        return { alerts: [callout(near ? "towersSideOut" : "towersSideIn")] };
      }
      return { alerts: [callout(near ? "towersOut" : "towersIn", { values: { direction } })] };
    },
  },
  {
    id: "tablet-gravity-statue-collect",
    eventKind: "StartsUsingExtra",
    match: { id: "A2EB" },
    suppressMs: 1000,
    updateState: ({ event, state }) => {
      const corner = statueCorner(event);
      return corner === null
        ? state
        : { ...state, tablet: { ...state.tablet, statueCorner: corner } };
    },
  },
  {
    id: "tablet-gravity-towers-and-statues",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: gravityCasts },
    delayMs: beforeCastEnds(0),
    postRun: ({ state }) => ({
      alerts: [
        callout("towersThenCorner", {
          severity: "info",
          values: { corner: state.tablet.statueCorner ?? "safeCorner" },
        }),
      ],
    }),
  },
  {
    id: "tablet-gravity-explosion",
    eventKind: "ActionEffect",
    match: { source: tablet, abilityId: ["A2F1", "A2EF"] },
    suppressMs: 1000,
    postRun: ({ state }) => ({
      alerts: [callout("tabletCorner." + (state.tablet.statueCorner ?? "avoidStatues"))],
    }),
  },
] satisfies EncounterTriggers<State>;
