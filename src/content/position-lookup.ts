import type { PositionOutcome, PositionRequest } from "$src/engine/input/position-query";
import type { ActorReference } from "$src/engine/world/actor-view";
import {
  type EvidenceOptions,
  type HeadingSample,
  type Sample,
  missingPositionRequest,
  positionEvidence,
} from "$src/engine/world/position-evidence";
import type { world } from "$src/engine/world/world";

type WorldView = ReturnType<typeof world.queries>;
type QueryTiming = Pick<PositionRequest, "maxAgeMs" | "timeoutMs">;
type PositionLookup<Position> = {
  sample: (
    world: WorldView,
    actor: ActorReference | string | null | undefined,
  ) => Position | undefined;
  withQuery: (timing: QueryTiming) => {
    sample: (
      world: WorldView,
      actor: ActorReference | null,
      reply?: PositionOutcome,
    ) => Position | undefined;
    request: (world: WorldView, actor: ActorReference | null) => PositionRequest | undefined;
  };
};

export function positionLookup(
  evidence: EvidenceOptions & { required: "heading" },
): PositionLookup<HeadingSample>;
export function positionLookup(evidence: EvidenceOptions): PositionLookup<Sample>;
export function positionLookup(evidence: EvidenceOptions): PositionLookup<Sample> {
  const options = { ...evidence };
  return {
    sample: (world, actor) => positionEvidence(world, actor, options),
    withQuery(timing) {
      const budget = { ...timing };
      return {
        sample: (world, actor, reply) => positionEvidence(world, actor, options, reply),
        request: (world, actor) => missingPositionRequest(world, [actor], options, budget),
      };
    },
  };
}
