import {
  type ActorReference,
  type Point2,
  type RuleContext,
  missingPositionRequest,
  positionEvidence,
} from "$src/content/api";
import type { PositionOutcome, PositionRequest } from "$src/engine/input/position-query";

export type Replica = ActorReference;

// These replicas remain stationary until a movement observation replaces their spawn position.
const observedMaxAgeMs = 30000;

export function replicaRequest(
  replicas: readonly Replica[],
  world: RuleContext["world"],
  required: "position" | "heading" = "position",
): PositionRequest | undefined {
  return missingPositionRequest(
    world,
    replicas,
    { maxAgeMs: observedMaxAgeMs, required },
    { maxAgeMs: 1000, timeoutMs: 1000 },
  );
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
