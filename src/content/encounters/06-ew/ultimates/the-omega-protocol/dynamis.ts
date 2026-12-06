import {
  type Direction16,
  type Point2,
  bearingRadians,
  callout,
  direction8,
  isYou,
  memoryNpcId,
  memoryNumber,
  memoryPosition,
} from "$src/content/api";
import { omit, sortBy } from "es-toolkit";

import { type Phase, type State, type Triggers, omega, omegaM } from "./state";

type Trio = "near" | "distant";
type Tether = "green" | "blue";
type DodgeSetting = "mid" | "far";
type DodgeDistance = "close" | "inside" | "mid" | "far";
type Dodge = { distance: DodgeDistance; direction: Direction16 };
type DodgePair = { first: Dodge; second: Dodge; rotation: "left" | "right" };
type Clone = { kind: "male" | "female"; position: Point2 | null };
type ArmedClone = Clone & { position: Point2; inside: boolean };
type ClonePair = { male: ArmedClone; female: ArmedClone };
type ClonePairs = readonly [ClonePair | null, ClonePair | null];
export type DynamisState = {
  deltaTethers: Readonly<Record<string, Tether>>;
  trio: Readonly<Record<string, Trio>>;
  omegaTetherSeen: boolean;
  weapons: Readonly<Record<string, number>>;
  clones: Readonly<Record<string, Clone>>;
  clonePairs: ClonePairs | null;
  dodges: DodgePair | null;
};

export const initialDynamis = (): DynamisState => ({
  deltaTethers: {},
  trio: {},
  omegaTetherSeen: false,
  weapons: {},
  clones: {},
  clonePairs: null,
  dodges: null,
});

export function enterDynamis(state: Readonly<State>, phase: Phase): DynamisState {
  const next = { ...initialDynamis(), deltaTethers: state.dynamis.deltaTethers };
  if (state.phase !== "sigma" || phase !== "omega") {
    return next;
  }
  // Omega clones can appear before Run: Dynamis (Omega). The subsequent WeaponId change omits their identity.
  return { ...next, clones: state.dynamis.clones, weapons: state.dynamis.weapons };
}

function updateDynamis(state: Readonly<State>, patch: Partial<DynamisState>): State {
  return { ...state, dynamis: { ...state.dynamis, ...patch } };
}

function cloneKind(npc: string | undefined): Clone["kind"] | undefined {
  if (npc === "3D69") {
    return "male";
  }
  if (npc === "3D6A") {
    return "female";
  }
  return undefined;
}

function pairs(state: Readonly<DynamisState>): ClonePairs {
  // Higher actor IDs belong to the first attack. Preserve the slot when weapon evidence is missing.
  const sorted = sortBy(Object.entries(state.clones), [([id]) => -Number.parseInt(id, 16)]);
  const males = sorted.filter(([, clone]) => clone.kind === "male");
  const females = sorted.filter(([, clone]) => clone.kind === "female");
  const armed = (actor: (typeof sorted)[number] | undefined): ArmedClone | undefined => {
    if (actor === undefined) {
      return undefined;
    }
    const [id, clone] = actor;
    const weapon = state.weapons[id];
    return clone.position === null || weapon === undefined
      ? undefined
      : { ...clone, position: clone.position, inside: weapon === 4 };
  };
  const pairAt = (index: number): ClonePair | null => {
    const male = armed(males[index]);
    const female = armed(females[index]);
    return male === undefined || female === undefined ? null : { male, female };
  };
  return [pairAt(0), pairAt(1)];
}

function midDirection(point: Point2, eastWest: boolean): Direction16 {
  if (eastWest) {
    if (point.x < 100) {
      return point.y < 100 ? "WSW" : "WNW";
    }
    return point.y < 100 ? "ESE" : "ENE";
  }
  if (point.x < 100) {
    return point.y < 100 ? "NNE" : "SSE";
  }
  return point.y < 100 ? "NNW" : "SSW";
}

function axisDirection(point: Point2, eastWest: boolean): Direction16 {
  if (eastWest) {
    return point.x < 100 ? "W" : "E";
  }
  return point.y < 100 ? "N" : "S";
}

function anchor(pair: ClonePair): Point2 {
  return !pair.male.inside && pair.female.inside ? pair.female.position : pair.male.position;
}

function dodge(pair: ClonePair, eastWest: boolean, setting: DodgeSetting): Dodge {
  const direction = axisDirection(anchor(pair), eastWest);
  if (pair.female.inside) {
    return { distance: "close", direction };
  }
  if (pair.male.inside) {
    return { distance: "mid", direction };
  }
  if (setting === "far") {
    return { distance: "far", direction };
  }
  return { distance: "mid", direction: midDirection(pair.female.position, eastWest) };
}

function predictDodge(
  first: ClonePair,
  second: ClonePair,
  eastWest: boolean,
  setting: DodgeSetting,
): DodgePair {
  const rotationAnchor = (pair: ClonePair) =>
    setting === "mid" && !pair.male.inside ? pair.female.position : anchor(pair);
  const a = axisDirection(rotationAnchor(first), eastWest);
  const b = axisDirection(rotationAnchor(second), !eastWest);
  const sameHalf = (a === "N" || a === "W") === (b === "N" || b === "W");
  return {
    first: dodge(first, eastWest, setting),
    second: dodge(second, !eastWest, setting),
    rotation: sameHalf === eastWest ? "left" : "right",
  };
}

export const dynamisTriggers: Triggers = [
  {
    id: "delta-tethers",
    eventKind: "GainsEffect",
    match: { effectId: ["D70", "DB0"] },
    postRun: ({ event, state, world }) => {
      const color = event.effectId === "D70" ? "green" : "blue";
      return {
        state: updateDynamis(state, {
          deltaTethers: { ...state.dynamis.deltaTethers, [event.targetId]: color },
        }),
        alerts: world.player.matches(event.targetId)
          ? [callout(`deltaTether.${color}`, { severity: "info" })]
          : [],
      };
    },
  },
  {
    id: "swivel-cannon",
    eventKind: "StartsUsing",
    match: { abilityId: ["7B94", "7B95"], source: omega },
    postRun: ({ event }) => ({
      alerts: [
        callout(event.abilityId === "7B95" ? "awayFromEye" : "towardsEye", {
          severity: "info",
          durationMs: event.castTimeMs,
        }),
      ],
    }),
  },
  {
    id: "trio-debuff-collector",
    eventKind: "GainsEffect",
    match: { effectId: ["D72", "D73"] },
    updateState: ({ event, state }) =>
      updateDynamis(state, {
        trio: {
          ...state.dynamis.trio,
          [event.targetId]: event.effectId === "D72" ? "near" : "distant",
        },
      }),
  },
  {
    id: "delta-debuffs",
    eventKind: "ActionEffect",
    match: { abilityId: "7B6D" },
    condition: ({ state }) => state.phase === "delta",
    suppressMs: 5000,
    postRun: ({ world, state }) => {
      const id = world.player.id;
      if (id === undefined) {
        return {};
      }
      const debuff = state.dynamis.trio[id];
      if (debuff !== undefined) {
        return { alerts: [callout(`trio.${debuff}`, { durationMs: 8000 })] };
      }
      return state.dynamis.deltaTethers[id] !== "blue"
        ? {}
        : {
            alerts: [callout("unmarkedBlue", { severity: "info", durationMs: 8000 })],
          };
    },
  },
  {
    id: "sigma-location",
    eventKind: "ActionEffect",
    match: { abilityId: "8014", source: omegaM },
    delayMs: 5400,
    suppressMs: 1000,
    request: ({ event }) => ({ actorIds: [event.sourceId], maxAgeMs: 1000, timeoutMs: 500 }),
    postRun: ({ event, query }) => {
      const point =
        query?.kind === "positions"
          ? query.positions.find(({ actorId }) => actorId === event.sourceId)
          : undefined;
      const bearing = point === undefined ? undefined : bearingRadians({ x: 100, y: 100 }, point);
      return bearing === undefined
        ? { diagnostic: "sigma.position" }
        : {
            alerts: [
              callout("sigmaLocation", {
                durationMs: 26000,
                values: { direction: direction8(bearing) },
              }),
            ],
          };
    },
  },
  {
    id: "sigma-debuffs",
    eventKind: "ActionEffect",
    match: { abilityId: "7B04" },
    condition: ({ state }) => state.phase === "sigma",
    suppressMs: 5000,
    postRun: ({ state, world }) => {
      const debuff =
        world.player.id === undefined ? undefined : state.dynamis.trio[world.player.id];
      return {
        alerts: [
          debuff === undefined
            ? callout("noTrioDebuff", { severity: "info", durationMs: 5000 })
            : callout(`trio.${debuff}`, { durationMs: 16000 }),
        ],
      };
    },
  },
  {
    id: "clone-memory",
    eventKind: "CombatantMemory",
    condition: ({ state }) => state.phase === "sigma" || state.phase === "omega",
    updateState: ({ state, event }) => {
      const previous = state.dynamis.clones[event.id];
      const weapon = memoryNumber(event, "WeaponId");
      const kind = cloneKind(memoryNpcId(event)) ?? previous?.kind;
      if (event.change === "Remove") {
        return updateDynamis(state, {
          clones: omit(state.dynamis.clones, [event.id]),
          weapons: omit(state.dynamis.weapons, [event.id]),
        });
      }
      const patch: Partial<DynamisState> = {};
      if (weapon !== undefined) {
        patch.weapons = { ...state.dynamis.weapons, [event.id]: weapon };
      }
      if (kind !== undefined) {
        patch.clones = {
          ...state.dynamis.clones,
          [event.id]: { kind, position: memoryPosition(event) ?? previous?.position ?? null },
        };
      }
      return updateDynamis(state, patch);
    },
  },
  {
    id: "sigma-steel-blizzard",
    eventKind: "ActionEffect",
    match: { abilityId: "7B2E", source: omegaM },
    condition: ({ state }) => state.phase === "sigma",
    delayMs: 8000,
    suppressMs: 1000,
    postRun: ({ event, state }) => {
      const weapon = state.dynamis.weapons[event.sourceId];
      return weapon === undefined
        ? { diagnostic: "sigma.weapon" }
        : {
            alerts: [callout(weapon === 4 ? "sigmaMoveIn" : "sigmaWait")],
          };
    },
  },
  {
    id: "omega-debuffs",
    eventKind: "GainsEffect",
    match: { effectId: ["D72", "D73"] },
    condition: (context) => context.state.phase === "omega" && isYou(context),
    delayMs: ({ event }) => (event.durationMs > 40000 ? 35000 : 20000),
    postRun: ({ event }) => ({
      alerts: [
        callout(event.effectId === "D72" ? "trio.near" : "trio.distant", { durationMs: 8000 }),
      ],
    }),
  },
  {
    id: "omega-tether-detector",
    eventKind: "Tether",
    match: { id: "0059" },
    condition: ({ state }) => state.phase === "omega",
    suppressMs: 30000,
    updateState: ({ state }) => updateDynamis(state, { omegaTetherSeen: true }),
  },
  {
    id: "omega-tether-bait",
    eventKind: "GainsEffect",
    match: { effectId: "D74", count: "03" },
    condition: (context) =>
      context.state.phase === "omega" && !context.state.dynamis.omegaTetherSeen && isYou(context),
    alert: callout("baitTethers", { severity: "alarm", durationMs: 8000 }),
  },
  {
    id: "omega-pre-safe",
    eventKind: "ActionEffect",
    match: { abilityId: "8015", source: omegaM },
    delayMs: 4000,
    suppressMs: 1000,
    request: ({ state }) => {
      const actorIds = Object.entries(state.dynamis.clones)
        .filter(([, clone]) => clone.position === null)
        .map(([id]) => id);
      return actorIds.length === 0 ? undefined : { actorIds, maxAgeMs: 1000, timeoutMs: 500 };
    },
    postRun: ({ state, context, query }) => {
      const clones = { ...state.dynamis.clones };
      if (query?.kind === "positions") {
        for (const sample of query.positions) {
          const clone = clones[sample.actorId];
          if (clone !== undefined) {
            clones[sample.actorId] = { ...clone, position: { x: sample.x, y: sample.y } };
          }
        }
      }
      const clonePairs = pairs({ ...state.dynamis, clones });
      const next = updateDynamis(state, { clones, clonePairs });
      const [pair] = clonePairs;
      if (pair === null) {
        return { state: next, diagnostic: "omega.clones" };
      }
      const preferMid =
        !pair.female.inside && !pair.male.inside && context.options.staffSwordDodge === "mid";
      let distance: DodgeDistance = preferMid ? "mid" : "far";
      if (pair.female.inside) {
        distance = "close";
      } else if (pair.male.inside) {
        distance = "inside";
      }
      const point = preferMid ? pair.female.position : anchor(pair);
      const select = preferMid ? midDirection : axisDirection;
      return {
        state: next,
        alerts: [
          callout("omegaPreSafe", {
            severity: "info",
            durationMs: 5500,
            values: { distance, northSouth: select(point, false), eastWest: select(point, true) },
          }),
        ],
      };
    },
  },
  {
    id: "omega-safe-spots",
    eventKind: "StartsUsing",
    match: { abilityId: ["7B9B", "7B9C"], source: omega },
    postRun: ({ event, state, context }) => {
      const [first, second] = state.dynamis.clonePairs ?? pairs(state.dynamis);
      if (first === null || second === null) {
        return { diagnostic: "omega.clones" };
      }
      const spots = predictDodge(
        first,
        second,
        event.abilityId === "7B9B",
        context.options.staffSwordDodge,
      );
      return {
        state: updateDynamis(state, { dodges: spots }),
        alerts: [
          callout("omegaSafe", {
            durationMs: event.castTimeMs,
            values: {
              firstDistance: spots.first.distance,
              firstDirection: spots.first.direction,
              secondDistance: spots.second.distance,
              secondDirection: spots.second.direction,
              rotation: spots.rotation,
            },
          }),
        ],
      };
    },
  },
  {
    id: "omega-safe-spot-reminder",
    eventKind: "StartsUsing",
    match: { abilityId: ["7B9B", "7B9C"], source: omega },
    delayMs: ({ event }) => event.castTimeMs,
    postRun: ({ state }) => {
      const spots = state.dynamis.dodges;
      if (spots === null) {
        return {};
      }
      return {
        alerts: [
          callout("omegaSafeReminder", {
            values: {
              distance: spots.second.distance,
              direction: spots.second.direction,
              rotation: spots.rotation,
            },
          }),
        ],
      };
    },
  },
];
