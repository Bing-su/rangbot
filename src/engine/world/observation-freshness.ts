type Freshness<Sample> =
  | Readonly<{ kind: "unobserved" }>
  | Readonly<{ kind: "available"; ageMs: number; observation: Sample }>
  | Readonly<{ kind: "stale"; ageMs: number; observation: Sample }>;

// Use one age boundary for change-driven evidence, e.g. age == maxAgeMs is still available.
const observationFreshness = <Sample extends Readonly<{ elapsedMs: number }>>(
  observation: Sample | undefined,
  elapsedMs: number,
  maxAgeMs?: number,
): Freshness<Sample> => {
  if (maxAgeMs !== undefined && (!Number.isSafeInteger(maxAgeMs) || maxAgeMs < 0)) {
    throw new RangeError("Observation freshness must be a nonnegative integer in milliseconds");
  }
  if (observation === undefined) {
    return Object.freeze({ kind: "unobserved" });
  }
  const ageMs = elapsedMs - observation.elapsedMs;
  return Object.freeze({
    kind: maxAgeMs !== undefined && ageMs > maxAgeMs ? "stale" : "available",
    ageMs,
    observation,
  });
};

export { observationFreshness };
