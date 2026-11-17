import {
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  callout,
  direction16,
  directions16,
  directions8,
  isYou,
  responses,
  rotate16,
} from "$src/content/api";

import { readOptions } from "./settings";
import type { State } from "./state";

function assignment({ state, world, context }: RuleContext<"StartsUsing", State>) {
  const next = { ...state, towers: [], cones: [] };
  const cone = state.cones.some((id) => world.player.matches(id));
  if (!cone && (world.player.id === undefined || state.cones.length !== 4)) {
    return { state: next, diagnostic: "insufficientEvidence" as const };
  }
  const strategy = readOptions(context.options).addPhaseStrat;
  const key = cone ? "coneOnYou" : "soakTower";
  if (strategy === "none" || state.towers.length !== 4) {
    return { state: next, alerts: [callout(key, { severity: "info" })] };
  }
  const sectors = directions8.filter((sector) => state.towers.includes(sector) !== cone);
  const sector = sectors[Number(strategy) - 1];
  if (sector === undefined) {
    return { state: next, diagnostic: "insufficientEvidence" as const };
  }
  return {
    state: next,
    alerts: [
      callout(cone ? "aimConeAt" : "soakTowerAt", {
        severity: "info",
        values: { direction: rotate16(sector, 1) },
      }),
    ],
  };
}

const addTriggers = [
  {
    id: "looming-emptiness",
    eventKind: "StartsUsing",
    match: { abilityId: "C33E", source: "Looming Shadow" },
    response: responses.knockback(),
  },
  {
    id: "tower-positions",
    eventKind: "StartsUsingExtra",
    match: { id: "C35D" },
    updateState: ({ state, event }) => {
      const bearing = bearingRadians({ x: 100, y: 100 }, event);
      if (bearing === undefined) {
        return state;
      }
      const sector = directions8[Math.floor(directions16.indexOf(direction16(bearing)) / 2)];
      return sector === undefined || state.towers.includes(sector)
        ? state
        : { ...state, towers: [...state.towers, sector] };
    },
  },
  {
    id: "cone-targets",
    eventKind: "headMarker",
    match: { markerId: "02D1" },
    updateState: ({ state, event }) =>
      state.cones.includes(event.targetId)
        ? state
        : { ...state, cones: [...state.cones, event.targetId] },
  },
  {
    id: "voidal-turbulence",
    eventKind: "StartsUsing",
    match: { abilityId: "C374", source: "Looming Shadow" },
    delayMs: 100,
    postRun: assignment,
  },
  {
    id: "curse-of-the-flesh",
    eventKind: "ActionEffect",
    match: { abilityId: "C369", source: "Soothing Shadow" },
    condition: isYou,
    alert: callout("cleanseDebuff", { severity: "info" }),
  },
  {
    id: "drain-touch",
    eventKind: "StartsUsing",
    match: { abilityId: "C362", source: "Protective Shadow" },
    condition: ({ world }) => world.player.isRole("tank"),
    suppressMs: 1000,
    postRun: ({ event }) => ({
      alerts: [callout("interruptShadow", { values: { name: event.source } })],
    }),
  },
  {
    id: "weight-of-nothing",
    eventKind: "StartsUsing",
    match: { abilityId: "C365", source: "Protective Shadow" },
    condition: isYou,
    response: responses.tankCleave(),
  },
  {
    id: "demon-eye",
    eventKind: "StartsUsing",
    match: { abilityId: "C366", source: "Aggressive Shadow" },
    suppressMs: 1000,
    alert: callout("lookMiddle", { severity: "info" }),
  },
] satisfies EncounterTriggers<State>;

export { addTriggers };
