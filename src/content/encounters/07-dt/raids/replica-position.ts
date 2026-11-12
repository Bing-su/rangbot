import { type Point2, type RuleContext, positionEvidence } from "$src/content/api";
import type { PositionOutcome, PositionRequest } from "$src/engine/input/position-query";

export type Replica = { id: string; generation: number | null };

// These replicas remain stationary until a movement observation replaces their spawn position.
const observedMaxAgeMs = 30000;
const sameActor = (replica: Replica, world: RuleContext["world"]) =>
  (world.actor(replica.id).generation ?? null) === replica.generation;

export function replicaRequest(
  replicas: readonly Replica[],
  world: RuleContext["world"],
): PositionRequest | undefined {
  if (!replicas.every((replica) => sameActor(replica, world))) {
    return undefined;
  }
  const missing = replicas.filter(
    ({ id }) => world.actorPosition(id, { maxAgeMs: observedMaxAgeMs }).kind !== "available",
  );
  return missing.length === 0
    ? undefined
    : { actorIds: [...new Set(missing.map(({ id }) => id))], maxAgeMs: 1000, timeoutMs: 1000 };
}

export function replicaPoint(
  replica: Replica,
  world: RuleContext["world"],
  query?: PositionOutcome,
  required: "position" | "heading" = "position",
): (Point2 & { heading?: number | undefined }) | undefined {
  return positionEvidence(
    world,
    replica.id,
    {
      maxAgeMs: observedMaxAgeMs,
      generation: replica.generation,
      required,
    },
    query,
  );
}
