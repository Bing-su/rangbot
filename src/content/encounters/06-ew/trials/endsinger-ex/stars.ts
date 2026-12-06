import {
  type ActorReference,
  type Direction8,
  type EncounterTrigger,
  type Point2,
  callout,
  direction8,
  hasCoordinate,
  headingBearingRadians,
  missingPositionRequest,
  positionEvidence,
  rotate8,
} from "$src/content/api";

import { type State, quadrant, queryTiming, recentHeading } from "./heads";

const knockback = new Set(["6FFB", "7000", "7001"]);
const intercardinals = ["NE", "SE", "SW", "NW"] as const;
type Corner = (typeof intercardinals)[number];
const corners = {
  NE: { x: 114, y: 86 },
  SE: { x: 114, y: 114 },
  SW: { x: 86, y: 114 },
  NW: { x: 86, y: 86 },
} satisfies Record<Corner, Point2>;
const headLean = {
  NW: { NE: "S", SE: "W", SW: "E", NW: null },
  SW: { NE: "W", SE: "N", SW: null, NW: "E" },
  NE: { NE: null, SE: "W", SW: "E", NW: "S" },
  SE: { NE: "W", SE: null, SW: "N", NW: "E" },
} as const;

function isCorner(direction: Direction8): direction is Corner {
  return intercardinals.some((corner) => corner === direction);
}

function starPosition({
  x,
  y,
  heading,
}: {
  x?: number | "" | undefined;
  y?: number | "" | undefined;
  heading?: number | "" | undefined;
}) {
  if (hasCoordinate(heading) && Math.round(heading) !== 0) {
    const bearing = direction8(headingBearingRadians(heading));
    return isCorner(bearing) ? corners[bearing] : undefined;
  }
  if (!hasCoordinate(x) || !hasCoordinate(y)) {
    return undefined;
  }
  return x === 100 && y === 100 ? undefined : { x, y };
}

function starAlert(id: string, position: Point2, head: number | undefined, durationMs: number) {
  const origin = quadrant(position);
  if (!isCorner(origin)) {
    return undefined;
  }
  const isKnockback = knockback.has(id);
  const dir = isKnockback ? origin : rotate8(origin, 4);
  const facing = head === undefined ? undefined : direction8(headingBearingRadians(head));
  const lean = facing !== undefined && isCorner(facing) ? headLean[origin][facing] : null;
  if (lean !== null) {
    return callout(isKnockback ? "knockbackLean" : "aoeLean", {
      durationMs,
      values: { dir, lean },
    });
  }
  return isKnockback
    ? callout("starKnockback", { durationMs, values: { dir } })
    : callout(`global.dir${dir}`, { durationMs });
}

const diairesis = {
  id: "diairesis-actor",
  eventKind: "GainsEffect",
  match: { effectId: "891", count: "187" },
  updateState: ({ state, event, world }) => ({
    ...state,
    diairesisId: world.actor(event.targetId).id ?? null,
  }),
} satisfies EncounterTrigger<State>;

const singleStar = {
  id: "single-star",
  eventKind: "StartsUsing",
  match: { abilityId: ["6FFA", "6FFB"] },
  capture: ({ state, world }) => ({ actor: world.actor(state.diairesisId ?? undefined).reference }),
  request: ({ capture, world }) =>
    missingPositionRequest(world, [capture.actor], recentHeading, queryTiming),
  postRun: ({ event, capture, world, query }) => {
    const star = starPosition(event);
    if (star === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const head = positionEvidence(world, capture.actor, recentHeading, query);
    const alert = starAlert(event.abilityId, star, head?.heading, 6000);
    return { alerts: alert === undefined ? [] : [alert] };
  },
} satisfies EncounterTrigger<State, { actor: ActorReference | null }>;

const laterStars = {
  id: "star-order",
  eventKind: "ActionEffect",
  match: { abilityId: ["6FFE", "6FFF", "7000", "7001"] },
  delayMs: ({ event }) => (event.abilityId === "6FFF" || event.abilityId === "7001" ? 6500 : 0),
  postRun: ({ event }) => {
    const star = starPosition(event.sourceSnapshot);
    if (star === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const alert = starAlert(event.abilityId, star, undefined, 3000);
    return { alerts: alert === undefined ? [] : [alert] };
  },
} satisfies EncounterTrigger<State>;

export const starTriggers = [diairesis, singleStar, laterStars] as const;
