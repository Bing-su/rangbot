import {
  type Direction8,
  type EncounterTriggers,
  type RuleContext,
  callout,
  produce,
} from "$src/content/api";
import { z } from "zod";

import { addChainLink, blobTowerPattern, coilExit, inLineOrder, towerIndex } from "./flesh-model";
import type { State } from "./state";

const coilStarts = new Map<string, Direction8>([
  ["B4B8", "E"],
  ["B4B9", "W"],
  ["B4BA", "N"],
  ["B4BB", "S"],
]);
const earlyDurations = { 1: 20000, 2: 25000, 3: 21000, 4: 21000 } as const;

function personalOrder(state: State, playerId: string | undefined) {
  return playerId === undefined ? undefined : state.flesh.orders[playerId];
}

function fleshChains(state: State, playerId: string | undefined, alpha: boolean) {
  const order = personalOrder(state, playerId);
  if (order === undefined) {
    return { alerts: [callout("global.getTowers")] };
  }
  const direction = alpha ? state.flesh.towers[towerIndex[order]] : undefined;
  const key = `fleshChains${alpha ? "alpha" : "beta"}${order}${alpha && order < 3 && direction !== undefined ? "Direction" : ""}`;
  return {
    alerts: [
      callout(key, {
        values: {
          exit: coilExit(state.flesh, !alpha) ?? "unknown",
          direction: direction ?? "unknown",
        },
      }),
    ],
  };
}

function reportOrder(state: State, playerId: string | undefined) {
  const order = personalOrder(state, playerId);
  if (order === undefined) {
    return undefined;
  }
  const bond = state.flesh.bond;
  const messageKey = bond === null ? "fleshOrder" : `fleshOrder${bond}${order}`;
  return callout(messageKey, {
    severity: "info",
    durationMs: 10000,
    speechKey: bond === null ? messageKey : `${messageKey}Speech`,
    values: { num: order },
  });
}

function towerFollowup({ event, state, world }: RuleContext<"ActionEffect", State>) {
  const order = personalOrder(state, world.player.id);
  const count = state.flesh.chainLinks.length;
  if (event.abilityId === "B4B4") {
    return state.flesh.bond === "beta" && order !== undefined && towerIndex[order] + 1 === count
      ? { alerts: [callout("fleshChainTower", { values: { num: count } })] }
      : undefined;
  }
  if (!world.player.matches(event.targetId)) {
    return undefined;
  }
  if (event.abilityId === "B4B3" && state.flesh.bond === "beta") {
    return {
      alerts: [callout(state.flesh.splits < 5 ? "fleshMiddle" : "fleshOut", { severity: "info" })],
    };
  }
  return event.abilityId === "B4B7" && state.flesh.bond === "alpha" && order === state.flesh.splits
    ? { alerts: [callout("fleshMiddle", { severity: "info" })] }
    : undefined;
}

// Alpha is received much earlier than an order with the same deadline; preserve that delivery order.
export const fleshTriggers = [
  {
    id: "flesh-bond",
    eventKind: "GainsEffect",
    match: { effectId: ["1290", "1292"] },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    updateState: ({ event, state }) =>
      produce(state, (draft) => {
        draft.flesh.bond = event.effectId === "1290" ? "alpha" : "beta";
      }),
  },
  {
    id: "flesh-alpha-initial",
    eventKind: "GainsEffect",
    match: { effectId: "1290" },
    condition: ({ event, world }) =>
      event.durationMs >= 35000 && world.player.matches(event.targetId),
    task: { key: () => "1290", policy: "keepPending" },
    delayMs: ({ event }) => (event.durationMs > 37000 ? 31000 : 26000),
    postRun: ({ event, state }) => {
      const index = event.durationMs > 40000 ? 1 : 0;
      const direction = state.flesh.towers[index];
      return {
        alerts: [
          callout(`fleshAlphaInitial${index + 3}${direction === undefined ? "" : "Direction"}`, {
            values: { direction: direction ?? "unknown" },
          }),
        ],
      };
    },
  },
  {
    id: "flesh-orders",
    eventKind: "GainsEffect",
    match: { effectId: ["BBC", "BBD", "BBE", "D7B"] },
    initialLocalState: () => ({ reportUntilMs: 0 }),
    task: {
      key: () => "order",
      policy: "keepPending",
    },
    delayMs: 500,
    updateState: ({ event, state, world }) =>
      produce(state, (draft) => {
        const order = inLineOrder(event.effectId);
        const targetId = world.actor(event.targetId).id;
        if (order !== undefined && targetId !== undefined) {
          draft.flesh.orders[targetId] = order;
        }
      }),
    postRun: ({ state, world, localState, nowMs }) => {
      const reportUntilMs = z.number().safeParse(localState.reportUntilMs).data;
      if (reportUntilMs !== undefined && nowMs < reportUntilMs) {
        return undefined;
      }
      const alert = reportOrder(state, world.player.id);
      return alert === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { localState: { reportUntilMs: nowMs + 500 }, alerts: [alert] };
    },
  },
  {
    id: "phagocyte-spotlight",
    eventKind: "StartsUsingExtra",
    match: { id: "B4B6" },
    suppressMs: 10000,
    delayMs: 100,
    updateState: ({ event, state }) => {
      const towers = blobTowerPattern(event);
      return towers === undefined ? state : { ...state, flesh: { ...state.flesh, towers } };
    },
    postRun: ({ state, world }) => {
      if (state.flesh.bond !== "alpha") {
        return undefined;
      }
      const order = personalOrder(state, world.player.id);
      if (order === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const index = towerIndex[order];
      const direction = state.flesh.towers[index];
      return direction === undefined
        ? { diagnostic: "insufficientEvidence" }
        : {
            alerts: [
              callout(order > 2 ? "fleshInnerTower" : "fleshOuterTower", {
                severity: "info",
                durationMs: earlyDurations[order],
                values: { num: index + 1, direction },
              }),
            ],
          };
    },
  },
  {
    id: "cursed-coil-start",
    eventKind: "StartsUsing",
    match: { abilityId: ["B4B8", "B4B9", "B4BA", "B4BB"], source: "Lindwurm" },
    updateState: ({ event, state }) => ({
      ...state,
      flesh: { ...state.flesh, coilStart: coilStarts.get(event.abilityId) ?? null },
    }),
  },
  {
    id: "cursed-coil-draw-in",
    eventKind: "ActionEffect",
    match: { abilityId: "B4B6" },
    delayMs: 3000,
    suppressMs: 10000,
    alert: callout("fleshDrawIn"),
  },
  {
    id: "skinsplitter",
    eventKind: "ActionEffect",
    match: { abilityId: "B4BC" },
    suppressMs: 1000,
    updateState: ({ state }) =>
      produce(state, (draft) => {
        draft.flesh.splits += 1;
      }),
    postRun: ({ state }) =>
      state.flesh.splits === 7 ? { alerts: [callout("fleshOutOfCoil")] } : undefined,
  },
  {
    id: "cell-chain",
    eventKind: "Tether",
    match: { id: "016E" },
    condition: ({ state }) => state.phase === "doorboss",
    postRun: ({ event, state, world }) => {
      const sourceId = world.actor(event.sourceId).id;
      const targetId = world.actor(event.targetId).id;
      if (sourceId === undefined || targetId === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const flesh = addChainLink(state.flesh, sourceId, targetId);
      if (flesh === state.flesh) {
        return undefined;
      }
      const count = flesh.chainLinks.length;
      const order = personalOrder(state, world.player.id);
      const next = { ...state, flesh };
      if (flesh.bond !== "beta" || order === count) {
        return { state: next };
      }
      const tower = order !== undefined && towerIndex[order] + 1 === count;
      return {
        state: next,
        alerts: [
          callout(tower ? "fleshTetherTower" : "fleshTether", {
            severity: "info",
            values: { num: count },
          }),
        ],
      };
    },
  },
  {
    id: "flesh-chains",
    eventKind: "GainsEffect",
    match: { effectId: ["1291", "1293"] },
    condition: ({ event, state, world }) =>
      state.phase === "doorboss" && world.player.matches(event.targetId),
    postRun: ({ event, state, world }) =>
      fleshChains(state, world.player.id, event.effectId === "1291"),
  },
  {
    id: "flesh-tower-followup",
    eventKind: "ActionEffect",
    match: { abilityId: ["B4B4", "B4B3", "B4B7"] },
    instance: (event) => event.abilityId,
    suppressMs: ({ event }) => (event.abilityId === "B4B4" ? 1000 : 0),
    postRun: towerFollowup,
  },
] satisfies EncounterTriggers<State>;
