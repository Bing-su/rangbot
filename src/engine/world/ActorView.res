open WorldLog

type reference = {id: string, generation: Null.t<float>}
type role = string
type definition = GameJobs.job
let roleName = (job: definition) => job.combatRole->Option.map(role => (role :> string))
@tag("kind")
type job =
  | @as("unobserved") Unobserved({observation?: ActorJobs.observation, definition?: definition})
  | @as("available")
  Available({
      ageMs: float,
      observation: ActorJobs.observation,
      definition: option<definition>,
    })
  | @as("stale")
  Stale({
      ageMs: float,
      observation: ActorJobs.observation,
      definition: option<definition>,
    })

type roles = {
  // Classifications at this snapshot, with no age limit or action readiness check.
  isTank: bool,
  isHealer: bool,
  isDps: bool,
  isSupport: bool,
}
type capabilities = {
  canInterrupt: bool,
  canStun: bool,
  canCleanse: bool,
  canFeint: bool,
}

type facts = {...roles, ...capabilities, definition: option<definition>}
let classify = (current: option<definition>): facts => {
  let has = capability =>
    switch current {
    | None => false
    | Some(job) => job.capabilities->Array.includes(capability)
    }
  let combatRole = current->Option.flatMap(roleName)
  let isTank = combatRole == Some("tank")
  let isHealer = combatRole == Some("healer")
  {
    definition: current,
    isTank,
    isHealer,
    isDps: combatRole == Some("dps"),
    isSupport: isTank || isHealer,
    canInterrupt: has(Silence),
    canStun: has(Stun),
    canCleanse: has(Cleanse),
    canFeint: has(Feint),
  }
}
// Actor views are also created for ID-only lookups. Classify each catalog job once.
let factsFor = {
  let missing = classify(None)
  let byJob =
    GameJobs.abbreviations
    ->Array.map(name => {
      let id = GameJobs.idFor(JobIds.jobIds, name)
      (id, classify(GameJobs.jobs.get(id)))
    })
    ->Map.fromArray
  (observation: option<ActorJobs.observation>) =>
    switch observation {
    | Some(entry) => byJob->Map.get(entry.job)->Option.getOr(missing)
    | None => missing
    }
}

type methods = {
  id: option<string>,
  generation: option<float>,
  matches: string => bool,
  matchesOptional: option<string> => bool,
  ...roles,
  ...capabilities,
  matchesReference: Null.t<reference> => bool,
  job: option<float> => job,
  isJob: (string, option<float>) => bool,
  role: option<float> => option<role>,
  isRole: (role, option<float>) => bool,
  isCategory: (string, option<float>) => bool,
  hasCapability: (string, option<float>) => bool,
}
type getter = {get: unit => Null.t<reference>, enumerable: bool, configurable: bool}
type getterFields = {reference: getter}
type t = {...methods, reference: Null.t<reference>}

let isKnownNonTank = (actor: t) => actor.isHealer || actor.isDps

@val @scope("Object")
external withReference: (methods, getterFields) => t = "defineProperties"
let jobResult = (observation, elapsedMs, maxAgeMs) => {
  let freshness = ObservationFreshness.observationFreshness(observation, elapsedMs, maxAgeMs, (
    sample: ActorJobs.observation,
  ) => sample.elapsedMs)
  freeze(
    switch freshness {
    | ObservationFreshness.Unobserved(_) => Unobserved({})
    | ObservationFreshness.Available({ageMs, observation}) =>
      Available({ageMs, observation, definition: GameJobs.jobs.get(observation.job)})
    | ObservationFreshness.Stale({ageMs, observation}) =>
      Stale({ageMs, observation, definition: GameJobs.jobs.get(observation.job)})
    },
  )
}

let observationFor = (record: option<ActorJobs.record>, id, unbound) =>
  switch id {
  | None => unbound
  | Some(_) => record->Option.flatMap(record => record.observation)
  }

let recordFor = (state: ActorStore.state, id) =>
  id->Option.flatMap(id => ActorStore.job(state.records, id))

let observedJob = (state, id, unbound, elapsedMs) =>
  jobResult(observationFor(recordFor(state, id), id, unbound), elapsedMs, None)

// Each callback closes over its own observation and the actor generation it belongs to.
let actorView = (state: ActorStore.state, id, elapsedMs, unbound) => {
  let record = recordFor(state, id)
  let removed = record->Option.flatMap(record => record.removed)->Option.getOr(false)
  let generation = record->Option.map(record => record.generation)
  let observation = observationFor(record, id, unbound)
  let matches = other =>
    switch id {
    | Some(id) => Some(id) == ActorIdentity.normalizeActorId(other)
    | None => false
    }
  let reference = () =>
    switch id {
    | Some(id) if !removed => Null.make(freeze({id, generation: generation->Null.fromOption}))
    | _ => Null.null
    }
  let matchesReference = other =>
    other
    ->Null.toOption
    ->Option.mapOr(false, (other: reference) =>
      !removed && matches(other.id) && generation == Null.toOption(other.generation)
    )
  let job = jobResult(observation, elapsedMs, _)
  let facts = factsFor(observation)
  let definition = maxAgeMs =>
    switch maxAgeMs {
    | None => facts.definition
    | Some(_) =>
      switch job(maxAgeMs) {
      | Available({definition}) => definition
      | _ => None
      }
    }
  let role = maxAgeMs => definition(maxAgeMs)->Option.flatMap(roleName)
  let hasCapability = (capability, maxAgeMs) =>
    definition(maxAgeMs)->Option.mapOr(false, value =>
      value.capabilities->Array.some(item => (item :> string) == capability)
    )
  let methods = {
    isTank: facts.isTank,
    isHealer: facts.isHealer,
    isDps: facts.isDps,
    isSupport: facts.isSupport,
    canInterrupt: facts.canInterrupt,
    canStun: facts.canStun,
    canCleanse: facts.canCleanse,
    canFeint: facts.canFeint,
    id,
    generation: removed ? None : generation,
    matches,
    matchesOptional: other => other->Option.mapOr(false, matches),
    matchesReference,
    job,
    isJob: (job, maxAgeMs) =>
      definition(maxAgeMs)->Option.mapOr(false, value => value.abbreviation == job),
    role,
    isRole: (expected, maxAgeMs) => role(maxAgeMs) == Some(expected),
    isCategory: (category, maxAgeMs) =>
      definition(maxAgeMs)->Option.mapOr(false, value => (value.category :> string) == category),
    hasCapability,
  }
  freeze(
    withReference(methods, {reference: {get: reference, enumerable: true, configurable: true}}),
  )
}
