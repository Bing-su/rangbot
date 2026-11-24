import {
  type Direction8,
  type RuleContext,
  bearingRadians,
  direction8,
  intercardinals,
  rotate8,
} from "$src/content/api";
import type { PositionOutcome, PositionRequest } from "$src/engine/input/position-query";

type World = RuleContext["world"];
const moonlitShadow = "Moonlit Shadow";
const positionMaxAgeMs = 30_000;

function moonlightPositionRequest(world: World, actorId: string): PositionRequest | undefined {
  if (world.actorPosition(actorId, { maxAgeMs: positionMaxAgeMs }).kind === "available") {
    return undefined;
  }
  return { actorIds: [actorId], maxAgeMs: 1000, timeoutMs: 1000 };
}

function moonlightCleave(
  world: World,
  actorId: string,
  query: PositionOutcome | undefined,
  right: boolean,
): Direction8 | undefined {
  const sample = world.actorPosition(actorId, { maxAgeMs: positionMaxAgeMs });
  const queried =
    query?.kind === "positions"
      ? query.positions.find((point) => world.actor(actorId).matches(point.actorId))
      : undefined;
  const point = queried ?? (sample.kind === "available" ? sample.observation.event : undefined);
  const bearing = point === undefined ? undefined : bearingRadians({ x: 100, y: 100 }, point);
  return bearing === undefined ? undefined : rotate8(direction8(bearing), right ? -2 : 2);
}

function moonlightQuadrant(
  cleaves: Readonly<Record<string, Direction8>>,
  dash: 1 | 2,
): Direction8 | undefined {
  const [first, second] = dash === 1 ? [cleaves["1"], cleaves["2"]] : [cleaves["3"], cleaves["4"]];
  if (first === undefined || second === undefined) {
    return undefined;
  }
  const blocked = new Set([
    rotate8(first, -1),
    rotate8(first, 1),
    rotate8(second, -1),
    rotate8(second, 1),
  ]);
  const safe = intercardinals.filter((dir) => !blocked.has(dir));
  return safe.length === 1 ? safe[0] : undefined;
}

export { moonlightCleave, moonlightPositionRequest, moonlightQuadrant, moonlitShadow };
