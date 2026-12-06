import {
  type ActorReference,
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  type RuleContext,
  callout,
  direction8,
  headingBearingRadians,
  positionEvidence,
  rotate8,
} from "$src/content/api";
import type { PositionOutcome } from "$src/engine/input/position-query";

import { octant } from "./snakes";
import { type State, queryTiming, source } from "./state";

const torchLanes = [
  "cornerNW",
  "cornerNE",
  "cornerSE",
  "cornerSW",
  "outsideNorth",
  "insideNorth",
  "outsideWest",
  "insideWest",
  "outsideEast",
  "insideEast",
  "outsideSouth",
  "insideSouth",
];
const blockedLanes: readonly (readonly string[])[] = [
  ["cornerNW"],
  ["outsideNorth"],
  ["outsideNorth"],
  ["cornerNE"],
  ["outsideWest"],
  ["insideWest", "insideNorth"],
  ["insideEast", "insideNorth"],
  ["outsideEast"],
  ["outsideWest"],
  ["insideWest", "insideSouth"],
  ["insideEast", "insideSouth"],
  ["outsideEast"],
  ["cornerSW"],
  ["outsideSouth"],
  ["outsideSouth"],
  ["cornerSE"],
];

function torchCell({ x, y }: Point2) {
  const column = Math.round((x - 85) / 10);
  const row = Math.round((y - 85) / 10);
  if (column < 0 || column > 3 || row < 0 || row > 3) {
    return undefined;
  }
  if (Math.abs(x - (85 + column * 10)) > 2 || Math.abs(y - (85 + row * 10)) > 2) {
    return undefined;
  }
  return row * 4 + column;
}

function torchSafety(positions: readonly (Point2 | undefined)[]) {
  const blocked = new Set<string>();
  for (const position of positions) {
    const cell = position === undefined ? undefined : torchCell(position);
    const lanes = cell === undefined ? undefined : blockedLanes[cell];
    if (lanes === undefined) {
      return [];
    }
    for (const lane of lanes) {
      blocked.add(lane);
    }
  }
  return torchLanes.filter((lane) => !blocked.has(lane));
}

function torchAlert(lanes: readonly string[]) {
  const [dir1, dir2] = lanes;
  if (lanes.length === 4 && lanes.every((lane) => lane.startsWith("inside"))) {
    return callout("insideSquare");
  }
  if (lanes.length === 1 && dir1 !== undefined) {
    return callout(`torch.${dir1}`);
  }
  if (lanes.length === 2 && dir1 !== undefined && dir2 !== undefined) {
    return callout("torchPair", { values: { dir1, dir2 } });
  }
  return undefined;
}

const ventDestinations = new Map<string, Direction8>([
  ["NW:E", "NE"],
  ["SE:N", "NE"],
  ["SW:NE", "NE"],
  ["NE:S", "SE"],
  ["SW:E", "SE"],
  ["NW:SE", "SE"],
  ["SE:W", "SW"],
  ["NE:SW", "SW"],
  ["NW:S", "SW"],
  ["SW:N", "NW"],
  ["NE:W", "NW"],
  ["SE:NW", "NW"],
]);
const adjacentVents = new Map<string, Direction8>([
  ["NE:NW", "S"],
  ["NE:SE", "W"],
  ["SE:SW", "N"],
  ["SW:NW", "E"],
]);
const ventOrder = ["NE", "SE", "SW", "NW"] as const;

function ventAlert(blocked: readonly (Direction8 | undefined)[]) {
  const [first, second] = ventOrder.filter((direction) => blocked.includes(direction));
  if (first === undefined || second === undefined) {
    return undefined;
  }
  const adjacent = adjacentVents.get(`${first}:${second}`);
  if (adjacent !== undefined) {
    return callout("ventSafe", { values: { dir: adjacent } });
  }
  return callout("ventPair", { values: { dir1: rotate8(first, -2), dir2: rotate8(second, -2) } });
}

const cloneSafe = [
  { axis: "x", coordinate: 100, key: "gorgospit.east-west" },
  { axis: "y", coordinate: 100, key: "gorgospit.north-south" },
  { axis: "x", coordinate: 90, key: "gorgospit.east" },
  { axis: "x", coordinate: 110, key: "gorgospit.west" },
  { axis: "y", coordinate: 90, key: "gorgospit.south" },
  { axis: "y", coordinate: 110, key: "gorgospit.north" },
] as const;

type ActorCapture = { actor: ActorReference | null; receivedAtMs: number };

const quadruped = {
  id: "quadruped-direction",
  eventKind: "StartsUsing",
  match: { abilityId: ["7A04", "7A05"], source },
  capture: ({ event, world, nowMs }) => ({
    actor: world.actor(event.sourceId).reference,
    receivedAtMs: nowMs,
  }),
  request: ({ capture }) =>
    capture.actor === null
      ? undefined
      : { actorIds: [capture.actor.id], notBeforeMs: capture.receivedAtMs, ...queryTiming },
  guard: ({ state }) => !state.final,
  postRun: ({ capture, event, world, query }) => {
    const observed = positionEvidence(
      world,
      capture.actor,
      { ...queryTiming, required: "heading", notBeforeMs: capture.receivedAtMs },
      query,
    );
    const motion = event.abilityId === "7A05" ? "crush" : "impact";
    const severity = "info";
    if (observed === undefined) {
      return { alerts: [callout(`quadruped.${motion}`, { severity })] };
    }
    const facing = direction8(headingBearingRadians(observed.heading));
    if (facing !== "N" && facing !== "S") {
      return { alerts: [callout(`quadruped.${motion}`, { severity })] };
    }
    const dir = motion === "crush" ? rotate8(facing, 4) : facing;
    return { alerts: [callout(`quadruped.${motion}-dir`, { severity, values: { dir } })] };
  },
} satisfies EncounterTrigger<State, ActorCapture>;

const firstClone = {
  id: "first-clone-position",
  eventKind: "StartsUsing",
  match: { abilityId: "7952" },
  condition: ({ state }) => state.flareTargets.length === 0,
  delayMs: 300,
  capture: ({ event, world, nowMs }) => ({
    actor: world.actor(event.sourceId).reference,
    receivedAtMs: nowMs,
  }),
  guard: ({ state }) => !state.final,
  request: ({ capture, nowMs }) =>
    capture.actor === null
      ? undefined
      : { actorIds: [capture.actor.id], notBeforeMs: nowMs, ...queryTiming },
  postRun: ({ capture, world, query }) => {
    const position = positionEvidence(
      world,
      capture.actor,
      { ...queryTiming, notBeforeMs: capture.receivedAtMs + 300 },
      query,
    );
    const direction = position === undefined ? undefined : octant(position);
    if (direction === "N" || direction === "S") {
      return { alerts: [callout("cloneEastWest")] };
    }
    if (direction === "E" || direction === "W") {
      return { alerts: [callout("cloneNorthSouth")] };
    }
    return {};
  },
} satisfies EncounterTrigger<State, ActorCapture>;

const gorgospit = {
  id: "gorgospit-position",
  eventKind: "StartsUsing",
  match: { abilityId: "7932" },
  condition: ({ state }) => state.gorgospit,
  guard: ({ state }) => !state.final,
  capture: ({ event, world, nowMs }) => ({
    actor: world.actor(event.sourceId).reference,
    receivedAtMs: nowMs,
  }),
  request: ({ capture }) =>
    capture.actor === null
      ? undefined
      : { actorIds: [capture.actor.id], notBeforeMs: capture.receivedAtMs, ...queryTiming },
  postRun: ({ capture, world, query }) => {
    const position = positionEvidence(
      world,
      capture.actor,
      { ...queryTiming, notBeforeMs: capture.receivedAtMs },
      query,
    );
    const safe =
      position === undefined
        ? undefined
        : cloneSafe.find(({ axis, coordinate }) => Math.abs(position[axis] - coordinate) < 3);
    return { alerts: safe === undefined ? [] : [callout(safe.key)] };
  },
} satisfies EncounterTrigger<State, ActorCapture>;

type VentCapture = { actors: readonly ActorReference[]; sampleFromMs: number };
type VentStateContext = Pick<RuleContext<"StartsUsing", State>, "state" | "nowMs">;
type VentResolutionContext = Pick<VentStateContext, "state"> &
  Pick<RuleContext<"StartsUsing", State>, "world"> & {
    readonly capture: VentCapture;
    readonly query?: PositionOutcome;
  };

function resolveVents({ state, capture, world, query }: VentResolutionContext, later: boolean) {
  const options = { ...queryTiming, notBeforeMs: capture.sampleFromMs };
  const blocked = capture.actors.map((actor) => {
    const sample = positionEvidence(world, actor, options, query);
    if (sample === undefined) {
      return undefined;
    }
    const origin = octant(sample);
    if (!later) {
      return origin;
    }
    if (sample.heading === undefined) {
      return undefined;
    }
    const facing = direction8(headingBearingRadians(sample.heading));
    return ventDestinations.get(`${origin}:${facing}`);
  });
  const alert = ventAlert(blocked);
  return {
    state: { ...state, vents: [], ventKind: null },
    alerts: alert === undefined ? [] : [alert],
  };
}

const ventHooks = {
  condition: ({ state }: Pick<VentStateContext, "state">) => state.vents.length === 2,
  delayMs: 500,
  suppressMs: 1000,
  guard: ({ state }: Pick<VentStateContext, "state">) => !state.final,
  capture: ({ state, nowMs }: VentStateContext) => ({
    actors: state.vents,
    sampleFromMs: nowMs + 500,
  }),
  request: ({ capture }: Pick<VentResolutionContext, "capture">) => ({
    actorIds: capture.actors.map(({ id }) => id),
    notBeforeMs: capture.sampleFromMs,
    ...queryTiming,
  }),
};

const initialVents = {
  id: "vent-initial-safe",
  eventKind: "StartsUsing",
  match: { abilityId: "7925" },
  ...ventHooks,
  postRun: (context) => resolveVents(context, false),
} satisfies EncounterTrigger<State, VentCapture>;

const laterVents = {
  id: "vent-later-safe",
  eventKind: "ActionEffect",
  match: { abilityId: ["7923", "7924"] },
  ...ventHooks,
  postRun: (context) => resolveVents(context, true),
} satisfies EncounterTrigger<State, VentCapture>;

const footfallsTorchSides = new Map<string, State["torchSide"]>([
  ["cornerNE,cornerSE,outsideEast", "E"],
  ["cornerNW,cornerSW,outsideWest", "W"],
]);

const torchSafetyRule = {
  id: "torch-safety",
  eventKind: "StartsUsing",
  match: { abilityId: "7927", source },
  delayMs: 500,
  suppressMs: 1000,
  guard: ({ state }) => !state.final,
  capture: ({ nowMs }) => ({ sampleFromMs: nowMs + 500 }),
  request: ({ state, capture }) =>
    state.torches.length === 0
      ? undefined
      : {
          actorIds: state.torches.map(({ id }) => id),
          notBeforeMs: capture.sampleFromMs,
          ...queryTiming,
        },
  postRun: ({ state, world, query, capture }) => {
    const evidence = { ...queryTiming, notBeforeMs: capture.sampleFromMs };
    const safe = torchSafety(
      state.torches.map((actor) => positionEvidence(world, actor, evidence, query)),
    );
    const next = { ...state, torches: [] };
    if (state.trailblaze === 1) {
      const torchSide = footfallsTorchSides.get(safe.join(",")) ?? null;
      return { state: { ...next, torchSide } };
    }
    const alert = torchAlert(safe);
    return { state: next, alerts: alert === undefined ? [] : [alert] };
  },
} satisfies EncounterTrigger<State, { sampleFromMs: number }>;

export const locationTriggers: EncounterTriggers<State> = [
  {
    id: "torch-collect",
    eventKind: "StartsUsing",
    match: { abilityId: "7927", source },
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.sourceId).reference;
      if (actor === null || state.torches.some(({ id }) => id === actor.id)) {
        return state;
      }
      return { ...state, torches: [...state.torches, actor] };
    },
  },
  torchSafetyRule,
  {
    id: "vent-initial-collect",
    eventKind: "StartsUsing",
    match: { abilityId: "7925" },
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.sourceId).reference;
      const vents = state.ventKind === "initial" ? state.vents : [];
      if (actor === null || vents.some(({ id }) => id === actor.id)) {
        return state;
      }
      return { ...state, ventKind: "initial", vents: [...vents, actor] };
    },
  },
  {
    id: "vent-later-collect",
    eventKind: "ActionEffect",
    match: { abilityId: ["7923", "7924"] },
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.sourceId).reference;
      const vents = state.ventKind === "later" ? state.vents : [];
      if (actor === null || vents.some(({ id }) => id === actor.id)) {
        return state;
      }
      return { ...state, ventKind: "later", vents: [...vents, actor] };
    },
  },
  initialVents,
  laterVents,
  quadruped,
  firstClone,
  gorgospit,
];
