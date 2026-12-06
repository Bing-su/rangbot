import { sameActor } from "$src/engine/actor-id";
import type { PositionOutcome, PositionRequest } from "$src/engine/input/position-query";

import type { ActorReference } from "./actor-view";
import type { world } from "./world";

type WorldView = ReturnType<typeof world.queries>;
type ActorTarget = ActorReference | string | null | undefined;
type Sample = Readonly<{ x: number; y: number; heading?: number | undefined; sampledAtMs: number }>;
type EvidenceOptions = {
  maxAgeMs: number;
  notBeforeMs?: number;
  required?: "position" | "heading";
};
type HeadingSample = Sample & { readonly heading: number };
export type { EvidenceOptions, HeadingSample, Sample };
type EvidenceResult<Position = Sample> =
  | { kind: "available"; sample: Position }
  | {
      kind: "missing";
      reason:
        | "invalidActor"
        | "actorChanged"
        | "unobserved"
        | "invalidated"
        | "stale"
        | "beforeWindow"
        | "heading";
    };

// Query samples have already passed the session's freshness and ownership checks.
// Keep each sample intact; a heading must belong to the coordinates returned with it.
function inspectSamples(
  view: WorldView,
  actorId: string,
  options: EvidenceOptions,
  query?: PositionOutcome,
): EvidenceResult {
  const observation = view.actorPosition(actorId, { maxAgeMs: options.maxAgeMs });
  const observed =
    observation.kind === "available"
      ? { ...observation.observation.event, sampledAtMs: observation.observation.elapsedMs }
      : undefined;
  const queried =
    query?.kind === "positions"
      ? query.positions.find((sample) => sameActor(actorId, sample.actorId))
      : undefined;
  const usable = (sample: Sample | undefined): sample is Sample =>
    sample !== undefined &&
    sample.sampledAtMs >= (options.notBeforeMs ?? 0) &&
    (options.required !== "heading" || sample.heading !== undefined);
  if (usable(observed) && (!usable(queried) || observed.sampledAtMs >= queried.sampledAtMs)) {
    return { kind: "available", sample: observed };
  }
  if (usable(queried)) {
    return { kind: "available", sample: queried };
  }
  const samples = [observed, queried].filter((sample) => sample !== undefined);
  if (samples.some((sample) => sample.sampledAtMs >= (options.notBeforeMs ?? 0))) {
    return { kind: "missing", reason: "heading" };
  }
  if (samples.length > 0) {
    return { kind: "missing", reason: "beforeWindow" };
  }
  return {
    kind: "missing",
    reason:
      observation.kind === "stale" || observation.kind === "invalidated"
        ? observation.kind
        : "unobserved",
  };
}

export function inspectPositionEvidence(
  view: WorldView,
  target: ActorTarget,
  options: EvidenceOptions & { required: "heading" },
  query?: PositionOutcome,
): EvidenceResult<HeadingSample>;
export function inspectPositionEvidence(
  view: WorldView,
  target: ActorTarget,
  options: EvidenceOptions,
  query?: PositionOutcome,
): EvidenceResult;
export function inspectPositionEvidence(
  view: WorldView,
  target: ActorTarget,
  options: EvidenceOptions,
  query?: PositionOutcome,
): EvidenceResult {
  // oxlint-disable-next-line anti-slop/no-runtime-typeof -- Actor references are structural values regardless of their realm or prototype.
  const isReference = typeof target === "object" && target !== null;
  const actor = view.actor(isReference ? target.id : (target ?? undefined));
  if (actor.id === undefined) {
    return { kind: "missing", reason: "invalidActor" };
  }
  if (isReference && !actor.matchesReference(target)) {
    return { kind: "missing", reason: "actorChanged" };
  }
  return inspectSamples(view, actor.id, options, query);
}

// Most mechanics only need the sample; diagnostics can inspect the rejection reason above.
export function positionEvidence(
  view: WorldView,
  target: ActorTarget,
  options: EvidenceOptions & { required: "heading" },
  query?: PositionOutcome,
): HeadingSample | undefined;
export function positionEvidence(
  view: WorldView,
  target: ActorTarget,
  options: EvidenceOptions,
  query?: PositionOutcome,
): Sample | undefined;
export function positionEvidence(
  view: WorldView,
  target: ActorTarget,
  options: EvidenceOptions,
  query?: PositionOutcome,
): Sample | undefined {
  const result = inspectPositionEvidence(view, target, options, query);
  return result.kind === "available" ? result.sample : undefined;
}

// Describe a query for missing evidence; the session still owns issuing and cancelling it.
export function missingPositionRequest(
  view: WorldView,
  actors: readonly (ActorReference | null)[],
  evidence: EvidenceOptions,
  timing: { maxAgeMs: number; timeoutMs: number },
): PositionRequest | undefined {
  const missing = new Set<string>();
  for (const reference of actors) {
    if (reference === null) {
      return undefined;
    }
    const actor = view.actor(reference.id);
    if (actor.id === undefined || !actor.matchesReference(reference)) {
      return undefined;
    }
    if (inspectSamples(view, actor.id, evidence).kind === "missing") {
      missing.add(actor.id);
    }
  }
  if (missing.size === 0) {
    return undefined;
  }
  const request: PositionRequest = { actorIds: [...missing], ...timing };
  if (evidence.notBeforeMs !== undefined) {
    request.notBeforeMs = evidence.notBeforeMs;
  }
  if (evidence.required === "heading") {
    request.required = ["heading"];
  }
  return request;
}
