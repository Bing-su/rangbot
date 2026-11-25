import {
  type EncounterTriggers,
  bearingRadians,
  beforeEffectExpires,
  callout,
  isYou,
} from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

import type { State } from "./state";

// shortcut: Counts planned Witchgleams only; include other lightning damage when mistake recovery is supported.
function condenserStacks(hits: number, long: boolean) {
  return hits + (long ? 1 : 0);
}

function mineDirection(x: number | "", y: number | ""): string | undefined {
  if (!hasCoordinate(x) || !hasCoordinate(y)) {
    return undefined;
  }
  const bearing = bearingRadians({ x: 100, y: 100 }, { x, y });
  return bearing === undefined
    ? undefined
    : ["NE", "SE", "SW", "NW"][Math.floor(bearing / (Math.PI / 2))];
}

function mineSafeSpot(mines: State["mines"], ability: string): string | undefined {
  const observed = Object.values(mines);
  // An incomplete hit set can leave an exploding mine looking safe.
  if (
    observed.length !== 4 ||
    observed.filter(({ hits }) => hits === 1).length !== 2 ||
    observed.filter(({ hits }) => hits === 2).length !== 2
  ) {
    return undefined;
  }
  const safeSide = ability === "95EC" ? ["NW", "SW"] : ["NE", "SE"];
  const safe = observed.filter(({ hits, direction }) => hits === 1 && safeSide.includes(direction));
  return safe.length === 1 ? safe[0]?.direction : undefined;
}

export const electrope = [
  {
    id: "electrope-positions",
    eventKind: "StartsUsing",
    match: { abilityId: "95C5", source: "Wicked Thunder" },
    postRun: ({ state, world }) => {
      const playerVariant = state.electropeUses > 0 || Object.keys(state.mines).length > 0;
      const next = { ...state, electropeUses: state.electropeUses + 1, star: null };
      if (!playerVariant && world.combatStart() === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [callout(playerVariant ? "electropeProtean" : "electropeCardinals")],
      };
    },
  },
  {
    id: "electromine-collect",
    eventKind: "AddedCombatant",
    match: { name: "Electromine" },
    postRun: ({ state, event, world }) => {
      const direction = mineDirection(event.x, event.y);
      const id = world.actor(event.id).id;
      if (id === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      if (direction === undefined) {
        const { [id]: _oldMine, ...mines } = state.mines;
        return { state: { ...state, mines }, diagnostic: "insufficientEvidence" };
      }
      return {
        state: {
          ...state,
          mines: { ...state.mines, [id]: { direction, hits: 0, lastHitMs: null } },
        },
      };
    },
  },
  {
    id: "electromine-hit",
    eventKind: "ActionEffect",
    match: { abilityId: "95C7", source: "Wicked Thunder", target: "Electromine" },
    updateState: ({ state, event, world, nowMs }) => {
      const id = world.actor(event.targetId).id;
      const mine = id === undefined ? undefined : state.mines[id];
      if (
        id === undefined ||
        mine === undefined ||
        (mine.lastHitMs !== null && nowMs - mine.lastHitMs < 1000)
      ) {
        return state;
      }
      return {
        ...state,
        mines: { ...state.mines, [id]: { ...mine, hits: mine.hits + 1, lastHitMs: nowMs } },
      };
    },
  },
  {
    id: "star-collect",
    eventKind: "GainsEffect",
    match: { effectId: "B9A", count: ["2F0", "2F1"] },
    updateState: ({ state, event }) => ({
      ...state,
      star: event.count === "2F0" ? "partners" : "spread",
    }),
  },
  {
    id: "electrope-spark",
    eventKind: "StartsUsing",
    match: { abilityId: ["95EC", "95ED"], source: "Wicked Thunder" },
    delayMs: 200,
    postRun: ({ state, event }) => {
      const next = { ...state, star: null };
      if (state.condenser !== null || state.witchgleamHits > 0) {
        return {
          state: next,
          alerts: [
            callout(state.condenser === "long" ? "electropePlayerLong" : "electropePlayer", {
              values: {
                dir: event.abilityId === "95EC" ? "W" : "E",
                mech: state.star ?? "unknown",
                stacks: condenserStacks(state.witchgleamHits, state.condenser === "long"),
              },
            }),
          ],
        };
      }
      const dir = mineSafeSpot(state.mines, event.abilityId);
      const consumed = { ...next, mines: {}, electropeUses: Math.max(1, state.electropeUses) };
      if (dir === undefined) {
        return { state: consumed, diagnostic: "insufficientEvidence" };
      }
      return {
        state: consumed,
        alerts: [callout("electropeMine", { values: { dir, mech: state.star ?? "unknown" } })],
      };
    },
  },
  {
    id: "condenser-collect",
    eventKind: "GainsEffect",
    match: { effectId: "F9F" },
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined) {
        return state;
      }
      const duration = event.durationMs > 30000 ? "long" : "short";
      return {
        ...state,
        condenser: world.player.matches(id) ? duration : state.condenser,
        condenserPlayers: { ...state.condenserPlayers, [id]: { name: event.target, duration } },
      };
    },
  },
  {
    id: "condenser-initial",
    eventKind: "GainsEffect",
    match: { effectId: "F9F" },
    condition: isYou,
    delayMs: 500,
    postRun: ({ state, event, world }) => {
      const duration = event.durationMs > 30000 ? "long" : "short";
      const same = Object.entries(state.condenserPlayers)
        .filter(([id, player]) => !world.player.matches(id) && player.duration === duration)
        .map(([, player]) => player.name)
        .join(", ");
      return {
        alerts: [
          callout(duration === "long" ? "condenserLong" : "condenserShort", {
            severity: "info",
            values: { same },
          }),
        ],
      };
    },
  },
  {
    id: "witchgleam-self",
    eventKind: "ActionEffect",
    match: { abilityId: "9786" },
    condition: isYou,
    suppressMs: 1000,
    updateState: ({ state }) => ({ ...state, witchgleamHits: state.witchgleamHits + 1 }),
  },
  {
    id: "witchgleam-reminder",
    eventKind: "StartsUsing",
    match: { abilityId: "95CE", source: "Wicked Thunder" },
    condition: ({ state }) => state.condenser === "long",
    delayMs: 3000,
    postRun: ({ state }) => ({
      alerts: [
        callout("condenserReminder", {
          severity: "info",
          values: { stacks: condenserStacks(state.witchgleamHits, true) },
        }),
      ],
    }),
  },
  {
    id: "condenser-expiry",
    eventKind: "GainsEffect",
    match: { effectId: "F9F" },
    condition: isYou,
    delayMs: beforeEffectExpires(7000),
    postRun: ({ state, event }) => ({
      alerts: [
        callout("condenserSpread", {
          values: { stacks: condenserStacks(state.witchgleamHits, event.durationMs > 30000) },
        }),
      ],
    }),
  },
] satisfies EncounterTriggers<State>;
