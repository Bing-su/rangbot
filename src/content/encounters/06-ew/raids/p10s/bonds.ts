import { type EncounterTrigger, beforeEffectExpires, callout, matchTable } from "$src/content/api";

export const boss = "Pandæmonium";

type BondMove = "spread" | "partners" | "roleStack";
type StackTarget = { id: string; name: string };
type BondOrder = { first: BondMove; second: BondMove };

export type BondState = {
  round: number;
  spreadDurationMs: number | null;
  targets: readonly StackTarget[];
  order: BondOrder | null;
};

export type State = {
  markerOffset: number | null;
  wingAssignment: "tether" | "stack" | "web" | null;
  meltdownSpread: boolean;
  bonds: BondState;
};

const spreadEffect = "DDE";
const partnersEffect = "DDF";
const stackEffect = "E70";
const effectMoves = new Map<string, BondMove>([
  [spreadEffect, "spread"],
  [partnersEffect, "partners"],
  [stackEffect, "roleStack"],
]);
const hitMoves = matchTable<BondMove>("abilityId", [
  ["82A2", "spread"],
  ["82A3", "partners"],
  ["87AE", "roleStack"],
]);
const leadTimes = [13000, 5000, 7000, 9000];

export function newBonds(round: number): BondState {
  return { round, spreadDurationMs: null, targets: [], order: null };
}

function leadTime({ round }: BondState): number {
  return leadTimes[round - 1] ?? 5000;
}

function combination(order: BondOrder) {
  if (order.first === "spread") {
    return order.second === "partners" ? "spreadThenPartners" : "spreadThenRoleStack";
  }
  return order.first === "partners" ? "partnersThenSpread" : "roleStackThenSpread";
}

function stackNames(targets: readonly StackTarget[]) {
  const [first, second] = targets;
  return first === undefined || second === undefined
    ? undefined
    : { player1: first.name, player2: second.name };
}

export const bondTriggers = [
  {
    id: "bonds-start",
    eventKind: "StartsUsing",
    match: { abilityId: "82A1", source: boss },
    updateState: ({ state }) => ({ ...state, bonds: newBonds(state.bonds.round + 1) }),
  },
  {
    id: "bonds-spread-timer",
    eventKind: "GainsEffect",
    match: { effectId: spreadEffect },
    condition: ({ state }) => state.bonds.spreadDurationMs === null,
    updateState: ({ state, event }) => ({
      ...state,
      bonds: { ...state.bonds, spreadDurationMs: event.durationMs },
    }),
  },
  {
    id: "bonds-plan",
    eventKind: "GainsEffect",
    match: { effectId: [partnersEffect, stackEffect] },
    postRun: ({ state, event, world }) => {
      const { bonds } = state;
      const move = event.effectId === partnersEffect ? "partners" : "roleStack";
      let targets = bonds.targets;
      if (move === "roleStack") {
        const id = world.actor(event.targetId).id;
        if (
          id !== undefined &&
          event.target !== "" &&
          targets.length < 2 &&
          !targets.some(({ id: targetId }) => targetId === id)
        ) {
          targets = [...targets, { id, name: event.target }];
        }
        if (bonds.order !== null && targets === bonds.targets) {
          return {};
        }
      } else if (bonds.order !== null) {
        return {};
      }
      if (bonds.spreadDurationMs === null) {
        return {
          state: { ...state, bonds: { ...bonds, targets } },
          diagnostic: "insufficientEvidence",
        };
      }
      const order: BondOrder =
        bonds.order ??
        (event.durationMs > bonds.spreadDurationMs
          ? { first: "spread", second: move }
          : { first: move, second: "spread" });
      const names = stackNames(targets);
      return {
        state: { ...state, bonds: { ...bonds, order, targets } },
        alerts:
          move === "roleStack" && names === undefined
            ? []
            : [
                callout(`${combination(order)}Preview`, {
                  severity: "info",
                  durationMs: 7000,
                  values: names,
                }),
              ],
      };
    },
  },
  {
    id: "bonds-first",
    eventKind: "GainsEffect",
    match: { effectId: [spreadEffect, partnersEffect, stackEffect] },
    delayMs: (context) => beforeEffectExpires(leadTime(context.state.bonds))(context),
    task: {
      key: ({ event }) => event.effectId,
      policy: "keepPending",
      cancelOn: { triggerId: "bonds-start" },
    },
    postRun: ({ state, event }) => {
      const { bonds } = state;
      const { order } = bonds;
      if (order === null || effectMoves.get(event.effectId) !== order.first) {
        return {};
      }
      const key = combination(order);
      const needsNames = order.first === "roleStack" || order.second === "roleStack";
      const names = stackNames(bonds.targets);
      return {
        alerts: [
          callout(needsNames && names === undefined ? `${key}Generic` : key, {
            durationMs: Math.max(leadTime(bonds) - 3000, 3000),
            values: names,
          }),
        ],
      };
    },
  },
  {
    id: "bonds-followup",
    eventKind: "ActionEffect",
    match: { abilityId: hitMoves.keys, source: boss },
    postRun: ({ state, event }) => {
      const { bonds } = state;
      const { order } = bonds;
      if (order === null) {
        return {};
      }
      const names = stackNames(bonds.targets);
      let key: string = order.second;
      if (order.second === "spread") {
        key = "global.spread";
      }
      if (order.second === "roleStack" && names === undefined) {
        key = "roleStackGeneric";
      }
      return {
        state: { ...state, bonds: { ...bonds, order: null } },
        alerts:
          hitMoves.get(event.abilityId) === order.first
            ? [callout(key, { severity: "info", values: names })]
            : [],
      };
    },
  },
] satisfies readonly EncounterTrigger<State>[];
