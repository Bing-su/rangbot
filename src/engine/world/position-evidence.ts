import type { PositionOutcome } from "$src/engine/input/position-query";

import type { world } from "./world";

type WorldView = ReturnType<typeof world.queries>;
type Sample = Readonly<{ x: number; y: number; heading?: number | undefined; sampledAtMs: number }>;
type EvidenceOptions = {
  maxAgeMs: number;
  notBeforeMs?: number;
  required?: "position" | "heading";
  generation?: number | null;
};

// Query samples have already passed the session's freshness and ownership checks.
// Keep each sample intact; a heading must belong to the coordinates returned with it.
export function positionEvidence(
  view: WorldView,
  id: string | undefined,
  options: EvidenceOptions,
  query?: PositionOutcome,
): Sample | undefined {
  if (id === undefined) {
    return undefined;
  }
  const actor = view.actor(id);
  if (options.generation !== undefined && (actor.generation ?? null) !== options.generation) {
    return undefined;
  }
  const observation = view.actorPosition(id, { maxAgeMs: options.maxAgeMs });
  const observed =
    observation.kind === "available"
      ? { ...observation.observation.event, sampledAtMs: observation.observation.elapsedMs }
      : undefined;
  const queried =
    query?.kind === "positions"
      ? query.positions.find(({ actorId }) => actor.matches(actorId))
      : undefined;
  const usable = (sample: Sample | undefined): sample is Sample =>
    sample !== undefined &&
    sample.sampledAtMs >= (options.notBeforeMs ?? 0) &&
    (options.required !== "heading" || sample.heading !== undefined);
  if (usable(observed) && (!usable(queried) || observed.sampledAtMs >= queried.sampledAtMs)) {
    return observed;
  }
  return usable(queried) ? queried : undefined;
}
