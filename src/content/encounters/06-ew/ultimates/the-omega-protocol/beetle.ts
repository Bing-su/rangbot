import { actionExecutionKey, callout, matchTable } from "$src/content/api";
import type { Player } from "$src/content/player-roles";

import { type State, type Target, type Triggers, markerId, omega } from "./state";

export type BeetleState = {
  inLine: Readonly<Record<string, Target & { order: number }>>;
  blaster: number;
  blasterAction: string | null;
  missile: number;
  solarRay: readonly string[];
};

export const initialBeetle = (): BeetleState => ({
  inLine: {},
  blaster: 0,
  blasterAction: null,
  missile: 0,
  solarRay: [],
});

const orders = matchTable("abilityId", [
  ["BBC", 1],
  ["BBD", 2],
  ["BBE", 3],
  ["D7B", 4],
]);

function assignedOrder(state: Readonly<State>, player: Player) {
  return player.id === undefined ? undefined : state.beetle.inLine[player.id]?.order;
}

function blasterAlert(round: number, order: number | undefined) {
  const values = { number: round };
  if (order === round) {
    return callout("blasterTower", { durationMs: 7000, values });
  }
  if (order !== undefined && Math.abs(round - order) === 2) {
    return callout("blasterTether", { durationMs: 7000, values });
  }
  return callout("round", { severity: "info", values });
}

function missileAlert(round: number, order: number | undefined) {
  const values = { number: round };
  return order === round
    ? callout("missileSpread", { values })
    : callout("round", { severity: "info", values });
}

export const beetleTriggers: Triggers = [
  {
    id: "in-line-collect",
    eventKind: "GainsEffect",
    match: { effectId: orders.keys },
    updateState: ({ event, state }) => {
      const order = orders.get(event.effectId);
      if (order === undefined) {
        return state;
      }
      const inLine = {
        ...state.beetle.inLine,
        [event.targetId]: { id: event.targetId, name: event.target, order },
      };
      return { ...state, beetle: { ...state.beetle, inLine } };
    },
  },
  {
    id: "in-line-cleanup",
    eventKind: "StartsUsing",
    match: { abilityId: ["7B03", "7B0B"], source: omega },
    updateState: ({ state }) => ({ ...state, beetle: { ...state.beetle, inLine: {} } }),
  },
  {
    id: "in-line-partner",
    eventKind: "GainsEffect",
    match: { effectId: orders.keys },
    condition: ({ state }) => state.phase === "p1",
    delayMs: 500,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const order = assignedOrder(state, world.player);
      if (order === undefined) {
        return {};
      }
      const partner = Object.values(state.beetle.inLine).find(
        (target) => target.order === order && !world.player.matches(target.id),
      );
      const values = { number: order };
      return {
        alerts: [
          partner === undefined
            ? callout("inLineUnknown", { severity: "info", durationMs: 5000, values })
            : callout("inLinePartner", {
                severity: "info",
                durationMs: 5000,
                values: { ...values, player: partner.name },
              }),
        ],
      };
    },
  },
  {
    id: "blaster-first",
    eventKind: "StartsUsing",
    match: { abilityId: "7B07", source: omega },
    postRun: ({ state, world }) => {
      const order = assignedOrder(state, world.player);
      return order === undefined ? {} : { alerts: [blasterAlert(1, order)] };
    },
  },
  {
    id: "blaster-next",
    eventKind: "ActionEffect",
    match: { abilityId: "7B08", source: omega },
    postRun: ({ event, state, world }) => {
      const key = actionExecutionKey(event);
      if (state.beetle.blasterAction === key) {
        return {};
      }
      const blaster = state.beetle.blaster + 1;
      const round = blaster + 1;
      return {
        state: { ...state, beetle: { ...state.beetle, blaster, blasterAction: key } },
        alerts: round < 5 ? [blasterAlert(round, assignedOrder(state, world.player))] : [],
      };
    },
  },
  {
    id: "missile-first",
    eventKind: "StartsUsing",
    match: { abilityId: "7B0D", source: omega },
    suppressMs: 1000,
    postRun: ({ state, world }) => ({
      alerts: [missileAlert(1, assignedOrder(state, world.player))],
    }),
  },
  {
    id: "missile-next",
    eventKind: "ActionEffect",
    match: { abilityId: "7B0E", source: omega },
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const missile = state.beetle.missile + 1;
      const round = missile + 1;
      return {
        state: { ...state, beetle: { ...state.beetle, missile } },
        alerts: round < 5 ? [missileAlert(round, assignedOrder(state, world.player))] : [],
      };
    },
  },
  {
    id: "diffuse-wave-cannon-kyrios",
    eventKind: "headMarker",
    condition: ({ event, state, world }) =>
      world.player.isRole("tank") && markerId(event.markerId, state.markerOffset) === "0017",
    suppressMs: 20000,
    alert: callout("kyriosCleaves"),
  },
  {
    id: "wave-cannon-kyrios",
    eventKind: "headMarker",
    condition: ({ event, state, world }) =>
      world.player.matches(event.targetId) &&
      markerId(event.markerId, state.markerOffset) === "0017",
    alert: callout("laserOnYou", { severity: "info" }),
  },
  {
    id: "solar-ray",
    eventKind: "StartsUsing",
    match: { abilityId: ["7E6A", "7E6B"], source: omega },
    postRun: ({ event, state, world }) => {
      const targets = [...new Set([...state.beetle.solarRay, event.targetId])];
      const next = {
        ...state,
        beetle: { ...state.beetle, solarRay: targets.length === 2 ? [] : targets },
      };
      if (world.player.matches(event.targetId)) {
        return { state: next, alerts: [callout("global.tankBusterOnYou")] };
      }
      const alerts =
        targets.length === 2 && !targets.some((id) => world.player.matches(id))
          ? [callout("tankBusters", { severity: "info" })]
          : [];
      return { state: next, alerts };
    },
  },
];
