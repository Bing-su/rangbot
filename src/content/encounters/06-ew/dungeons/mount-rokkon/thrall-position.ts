import {
  type ActorReference,
  type Direction8,
  type Point2,
  type RuleContext,
  bearingRadians,
  direction8,
  headingBearingRadians,
  missingPositionRequest,
  positionEvidence,
  rotate8,
} from "$src/content/api";
import type { PositionOutcome, PositionRequest } from "$src/engine/input/position-query";

type World = RuleContext["world"];
const freshPose = { maxAgeMs: 1000, required: "heading" } as const;
const queryTiming = { maxAgeMs: 1000, timeoutMs: 500 };

export function requestThrallPositions(
  world: World,
  actors: readonly ActorReference[],
): PositionRequest | undefined {
  return actors.length === 4
    ? missingPositionRequest(world, actors, freshPose, queryTiming)
    : undefined;
}

export function safeThrallDirection(
  center: Point2,
  world: World,
  actors: readonly ActorReference[],
  query: PositionOutcome | undefined,
): Direction8 | undefined {
  if (actors.length !== 4) {
    return undefined;
  }
  const outward: Direction8[] = [];
  for (const actor of actors) {
    const pose = positionEvidence(world, actor, freshPose, query);
    const bearing = pose === undefined ? undefined : bearingRadians(center, pose);
    if (pose === undefined || bearing === undefined) {
      return undefined;
    }
    const position = direction8(bearing);
    const facing = direction8(headingBearingRadians(pose.heading));
    if (rotate8(facing, 4) !== position) {
      outward.push(position);
    }
  }
  const [first, second] = outward;
  if (first === undefined || second === undefined || outward.length !== 2) {
    return undefined;
  }
  // In both formations, the safe pocket lies between the two outward-facing thralls.
  if (rotate8(first, 2) === second) {
    return rotate8(first, 1);
  }
  return rotate8(first, -2) === second ? rotate8(first, -1) : undefined;
}
