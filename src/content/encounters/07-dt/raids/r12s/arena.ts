import { type Direction8, type RuleContext, bearingRadians, direction8 } from "$src/content/api";

// Both tether mechanics use the same arena center and maximum observation age.
export function actorDirection(
  world: RuleContext["world"],
  actorId: string,
): Direction8 | undefined {
  const sample = world.actorPosition(actorId, { maxAgeMs: 30000 });
  if (sample.kind !== "available") {
    return undefined;
  }
  const bearing = bearingRadians({ x: 100, y: 100 }, sample.observation.event);
  return bearing === undefined ? undefined : direction8(bearing);
}
