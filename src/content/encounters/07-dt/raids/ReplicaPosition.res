// Replicas remain stationary until a movement observation replaces their spawn position.
let observedMaxAgeMs = 30000.0

type request = (
  PositionEvidence.actorsForPosition,
  PositionEvidence.world,
  option<string>,
) => option<PositionEvidence.request>

let replicaRequest: request = (replicas, world, required) =>
  PositionEvidence.missingPositionRequest(
    world,
    replicas,
    {maxAgeMs: observedMaxAgeMs, ?required},
    {maxAgeMs: 1000.0, timeoutMs: 1000.0},
  )

type point = (
  PositionEvidence.reference,
  PositionEvidence.world,
  option<PositionEvidence.outcome>,
  option<string>,
) => option<PositionEvidence.sample>

let replicaPoint: point = (
  replica: PositionEvidence.reference,
  world,
  query: option<PositionEvidence.outcome>,
  required,
) =>
  PositionEvidence.sample(world, Null.make(replica), {maxAgeMs: observedMaxAgeMs, ?required}, query)
