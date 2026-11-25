import {
  type Direction8,
  type Point2,
  callout,
  direction8,
  directions8,
  distance2d,
  headingBearingRadians,
  rotate8,
} from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

import { type SafeSpot, arenaCentre } from "./sand-spheres";

type Flank = "right" | "left";
type TempestCalloutValues = { range: Tempest["range"]; flank?: Flank; end?: SafeSpot["end"] };
type RelativeSpot = { end?: SafeSpot["end"]; flank: SafeSpot["flank"] };
export type Tempest = { range: "in" | "out"; flank?: Flank };

const southFacingSpots = {
  N: { end: "back", flank: "middle" },
  NE: { end: "back", flank: "left" },
  E: { flank: "left" },
  SE: { end: "front", flank: "left" },
  S: { end: "front", flank: "middle" },
  SW: { end: "front", flank: "right" },
  W: { flank: "right" },
  NW: { end: "back", flank: "right" },
} satisfies Readonly<Record<Direction8, RelativeSpot>>;

type CastCoordinates = {
  x?: number | "" | undefined;
  y?: number | "" | undefined;
  heading?: number | "" | undefined;
};
type Pose = Point2 & { heading: number };

export function tempestPose(pose: CastCoordinates): Pose | undefined {
  const { x, y, heading } = pose;
  if (!hasCoordinate(x) || !hasCoordinate(y) || !hasCoordinate(heading) || (x === 0 && y === 0)) {
    return undefined;
  }
  return { x, y, heading };
}

function relativeSpots(
  spots: readonly SafeSpot[],
  pose: Pose | undefined,
  rotated: boolean,
): readonly RelativeSpot[] {
  if (pose === undefined) {
    return rotated ? [] : spots;
  }
  const quarterTurn = Math.PI / 2;
  const bearing = headingBearingRadians(pose.heading);
  const nearestCardinal = Math.round(bearing / quarterTurn) * quarterTurn;
  // shortcut: the orb layout is only classified around the arena centre on cardinal axes. Use measured footprints if off-centre or diagonal casts need support.
  if (distance2d(arenaCentre, pose) > 2 || Math.abs(bearing - nearestCardinal) > 0.05) {
    return [];
  }
  const rotation = directions8.indexOf(direction8(nearestCardinal)) - directions8.indexOf("S");
  if (rotation === 0) {
    return spots;
  }
  return spots.map(({ end, flank }) => {
    const base = end === "front" ? "S" : "N";
    const flankStep = { left: -1, middle: 0, right: 1 }[flank];
    const world = rotate8(base, end === "front" ? flankStep : -flankStep);
    return southFacingSpots[rotate8(world, -rotation)];
  });
}

function preferredSpot(spots: readonly RelativeSpot[], flank: Flank | undefined) {
  const allowed = flank === undefined ? spots : spots.filter((spot) => spot.flank === flank);
  return allowed.find((spot) => spot.end === "back") ?? allowed[0];
}

function warning(range: Tempest["range"], flank?: Flank, end?: SafeSpot["end"]) {
  let key = `range.${range}`;
  if (flank !== undefined && end !== undefined) {
    key = "tempestCorner";
  } else if (flank !== undefined) {
    key = "tempestFlank";
  } else if (end !== undefined) {
    key = "tempestEnd";
  }
  const values: TempestCalloutValues = { range };
  if (flank !== undefined) {
    values.flank = flank;
  }
  if (end !== undefined) {
    values.end = end;
  }
  return callout(key, { durationMs: 7000, values });
}

export function tempestWarning(
  cast: Tempest,
  spots: readonly SafeSpot[],
  pose: Pose | undefined,
  rotated: boolean,
): ReturnType<typeof callout> {
  if (spots.length === 0) {
    return cast.flank === undefined
      ? callout(`range.${cast.range}`, { durationMs: 7000 })
      : warning(cast.range, cast.flank);
  }
  const safe = relativeSpots(spots, pose, rotated);
  const best = preferredSpot(safe, cast.flank);
  if (best === undefined && cast.flank !== undefined && pose !== undefined) {
    // The split cast also leaves the opposite flank safe at the outer range.
    const opposite = cast.flank === "right" ? "left" : "right";
    const outside = preferredSpot(safe, opposite);
    if (outside !== undefined) {
      return warning("out", opposite, outside.end);
    }
  }
  const centreIsSafe = safe.some(({ flank }) => flank === "middle");
  const flank = best?.flank === "middle" || centreIsSafe ? undefined : best?.flank;
  return warning(cast.range, cast.flank ?? flank, best?.end);
}
