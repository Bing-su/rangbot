import {
  type ActorReference,
  type Direction8,
  type EncounterTrigger,
  type Point2,
  callout,
  direction4,
  hasCoordinate,
  headingBearingRadians,
  missingPositionRequest,
  positionEvidence,
} from "$src/content/api";

export type HeadMechanic = "aoe" | "donut" | "N" | "E" | "S" | "W";
type Head = { position: Point2; mechanics: readonly HeadMechanic[] };
type HeadPhase = { count: 5 | 6; endsAt: number };
export type State = {
  elenchosCount: number;
  diairesisId: string | null;
  headPhase: HeadPhase | null;
  heads: Readonly<Record<string, Head>>;
  rewindHeads: Readonly<Record<string, Head>>;
  echoed: readonly string[];
};
type HeadCapture = { actor: ActorReference | null; expiresAt: number };

export const boss = "The Endsinger";
export const recentPosition = { maxAgeMs: 1500 };
export const queryTiming = { maxAgeMs: 750, timeoutMs: 750 };
export const recentHeading = { ...recentPosition, required: "heading" } as const;

const center = 100;
const sixHeadSlots = ["E", "NE", "NW", "W", "SE", "SW"] as const;
const rewindStep = new Map([
  ["178", 2],
  ["179", 1],
  ["17A", 0],
]);

export function quadrant({ x, y }: Point2): Direction8 {
  if (x < center) {
    return y < center ? "NW" : "SW";
  }
  return y < center ? "NE" : "SE";
}

function oppositeCardinal(heading: number) {
  return direction4(headingBearingRadians(heading) + Math.PI);
}

function resolveFive(heads: Readonly<Record<string, Head>>, index: number) {
  const all = Object.values(heads);
  if (all.length !== 5 || all.some((head) => head.mechanics.length <= index)) {
    return undefined;
  }
  const direction = all.find(({ mechanics }) => mechanics[0] !== "aoe" && mechanics[0] !== "donut")
    ?.mechanics[index];
  if (direction === undefined || direction === "aoe" || direction === "donut") {
    return undefined;
  }
  const donuts = all.filter(({ mechanics }) => mechanics[index] === "donut");
  const safe = donuts.filter(({ position: { x, y } }) => {
    switch (direction) {
      case "N":
        return y < center;
      case "E":
        return x > center;
      case "S":
        return y > center;
      case "W":
        return x < center;
      default:
        return false;
    }
  });
  return safe.length === 1 && safe[0] !== undefined ? quadrant(safe[0].position) : undefined;
}

function activePhase(state: Readonly<State>, nowMs: number, count: 5 | 6) {
  return state.headPhase?.count === count && nowMs < state.headPhase.endsAt;
}

const headPhaseRule = {
  id: "head-phase",
  eventKind: "ActionExecution",
  match: { abilityId: ["7007", "72B1"], source: boss },
  suppressMs: 1000,
  updateState: ({ state, event, nowMs }) => ({
    ...state,
    headPhase: { count: event.abilityId === "7007" ? 5 : 6, endsAt: nowMs + 50000 },
    heads: {},
    rewindHeads: {},
  }),
} satisfies EncounterTrigger<State>;

const initialHead = {
  id: "initial-five-head",
  eventKind: "GainsEffect",
  match: { effectId: "891", target: boss },
  condition: ({ state, nowMs }) => activePhase(state, nowMs, 5),
  delayMs: 500,
  capture: ({ state, world, event }) => ({
    actor: world.actor(event.targetId).reference,
    expiresAt: state.headPhase?.endsAt ?? 0,
  }),
  guard: ({ state, capture, nowMs }) =>
    activePhase(state, nowMs, 5) && state.headPhase?.endsAt === capture.expiresAt,
  request: ({ world, capture }) =>
    missingPositionRequest(world, [capture.actor], recentHeading, queryTiming),
  postRun: ({ state, capture, world, query }) => {
    const actor = capture.actor;
    const point = positionEvidence(world, actor, recentHeading, query);
    if (point === undefined || actor === null) {
      return { diagnostic: "insufficientEvidence" };
    }
    const direction = oppositeCardinal(point.heading);
    return {
      state: {
        ...state,
        heads: {
          ...state.heads,
          [actor.id]: { position: point, mechanics: state.heads[actor.id]?.mechanics ?? [] },
        },
      },
      alerts: [callout(`global.direction.${direction}`, { severity: "info" })],
    };
  },
} satisfies EncounterTrigger<State, HeadCapture>;

const fiveHeadCasts = {
  id: "five-head-casts",
  eventKind: "StartsUsing",
  match: { abilityId: ["6FFC", "7006", "7009", "700A"], source: boss },
  condition: ({ state, nowMs }) => activePhase(state, nowMs, 5),
  capture: ({ state, world, event }) => ({
    actor: world.actor(event.sourceId).reference,
    expiresAt: state.headPhase?.endsAt ?? 0,
  }),
  guard: ({ state, capture, nowMs }) =>
    activePhase(state, nowMs, 5) && state.headPhase?.endsAt === capture.expiresAt,
  request: ({ state, world, capture, event }) => {
    if (hasCoordinate(event.x) && hasCoordinate(event.y)) {
      return undefined;
    }
    if (capture.actor !== null && state.heads[capture.actor.id] !== undefined) {
      return undefined;
    }
    return missingPositionRequest(world, [capture.actor], recentPosition, queryTiming);
  },
  postRun: ({ state, event, capture, world, query }) => {
    if (capture.actor === null) {
      return { diagnostic: "insufficientEvidence" };
    }
    const id = capture.actor.id;
    const previous = state.heads[id];
    const heading = event.heading;
    let mechanic: HeadMechanic;
    if (event.abilityId === "7009") {
      mechanic = "aoe";
    } else if (event.abilityId === "700A") {
      mechanic = "donut";
    } else if (hasCoordinate(heading)) {
      mechanic = oppositeCardinal(heading);
    } else {
      return { diagnostic: "insufficientEvidence" };
    }
    const point =
      previous?.position ??
      (hasCoordinate(event.x) && hasCoordinate(event.y)
        ? { x: event.x, y: event.y }
        : positionEvidence(world, capture.actor, recentPosition, query));
    if (point === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const mechanics = [...(previous?.mechanics ?? []), mechanic];
    const heads = { ...state.heads, [id]: { position: point, mechanics } };
    const complete = Object.values(heads).every(
      (head) => head.mechanics.length === mechanics.length,
    );
    const safe = complete ? resolveFive(heads, mechanics.length - 1) : undefined;
    return {
      state: { ...state, heads },
      alerts: safe === undefined ? [] : [callout(`global.dir${safe}`, { severity: "info" })],
    };
  },
} satisfies EncounterTrigger<State, HeadCapture>;

const fiveHeadRewind = {
  id: "five-head-rewind",
  eventKind: "GainsEffect",
  match: { effectId: "808", target: boss },
  condition: ({ state, nowMs }) => activePhase(state, nowMs, 5),
  postRun: ({ state, event, world }) => {
    const id = world.actor(event.targetId).id;
    const index = rewindStep.get(event.count);
    const head = id === undefined ? undefined : state.heads[id];
    const mechanic = index === undefined ? undefined : head?.mechanics[index];
    if (id === undefined || head === undefined || mechanic === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const rewindHeads = {
      ...state.rewindHeads,
      [id]: { position: head.position, mechanics: [mechanic] },
    };
    if (Object.keys(rewindHeads).length !== 5) {
      return { state: { ...state, rewindHeads } };
    }
    const safe = resolveFive(rewindHeads, 0);
    return {
      state: { ...state, heads: {}, rewindHeads: {} },
      alerts: safe === undefined ? [] : [callout(`global.dir${safe}`, { durationMs: 5000 })],
    };
  },
} satisfies EncounterTrigger<State>;

const sixHeads = {
  id: "six-head-tether",
  eventKind: "Tether",
  match: { id: ["00BD", "00B5"], target: boss },
  condition: ({ state, nowMs }) => activePhase(state, nowMs, 6),
  delayMs: 500,
  capture: ({ state, world, event }) => ({
    actor: world.actor(event.sourceId).reference,
    expiresAt: state.headPhase?.endsAt ?? 0,
  }),
  guard: ({ state, capture, nowMs }) =>
    activePhase(state, nowMs, 6) && state.headPhase?.endsAt === capture.expiresAt,
  request: ({ world, capture }) =>
    missingPositionRequest(world, [capture.actor], recentPosition, queryTiming),
  postRun: ({ state, capture, world, query }) => {
    if (capture.actor === null) {
      return { diagnostic: "insufficientEvidence" };
    }
    const latest = positionEvidence(world, capture.actor, recentPosition, query);
    if (latest === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const heads = { ...state.heads, [capture.actor.id]: { position: latest, mechanics: [] } };
    if (Object.keys(heads).length !== 4) {
      return { state: { ...state, heads } };
    }
    const covered = new Set(
      Object.values(heads).map(({ position }) => {
        if (position.y === center) {
          return position.x < center ? "W" : "E";
        }
        return quadrant(position);
      }),
    );
    const [first, second] = sixHeadSlots.filter((direction) => !covered.has(direction));
    return {
      state: { ...state, heads: {}, headPhase: null },
      alerts:
        covered.size !== 4 || first === undefined || second === undefined
          ? []
          : [callout("sixHeadSafe", { severity: "info", values: { first, second } })],
    };
  },
} satisfies EncounterTrigger<State, HeadCapture>;

export const headTriggers = [
  headPhaseRule,
  initialHead,
  fiveHeadCasts,
  fiveHeadRewind,
  sixHeads,
] as const;
