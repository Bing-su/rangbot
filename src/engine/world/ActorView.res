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

type methods = {
  id: option<string>,
  generation: option<float>,
  matches: option<string> => bool,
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

let isKnownNonTank = (actor: t) =>
  switch actor.role(None) {
  | Some("healer" | "dps") => true
  | _ => false
  }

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

let recordFor = (state: ActorJobs.state, id) =>
  id->Option.flatMap(id => state.records->Dict.get(id))

let observedJob = (state, id, unbound, elapsedMs) =>
  jobResult(observationFor(recordFor(state, id), id, unbound), elapsedMs, None)

// Each callback closes over its own observation and the actor generation it belongs to.
let actorView = (state: ActorJobs.state, id, elapsedMs, unbound) => {
  let record = recordFor(state, id)
  let removed = record->Option.flatMap(record => record.removed)->Option.getOr(false)
  let generation = record->Option.map(record => record.generation)
  let observation = observationFor(record, id, unbound)
  let matches = other =>
    switch (id, other) {
    | (Some(id), Some(other)) => Some(id) == ActorIdentity.normalizeActorId(other)
    | _ => false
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
      !removed && matches(Some(other.id)) && generation == Null.toOption(other.generation)
    )
  let job = jobResult(observation, elapsedMs, _)
  let definition = maxAgeMs =>
    switch job(maxAgeMs) {
    | Available({definition}) => definition
    | _ => None
    }
  let role = maxAgeMs => definition(maxAgeMs)->Option.flatMap(roleName)
  let methods = {
    id,
    generation: removed ? None : generation,
    matches,
    matchesReference,
    job,
    isJob: (job, maxAgeMs) =>
      definition(maxAgeMs)->Option.mapOr(false, value => value.abbreviation == job),
    role,
    isRole: (expected, maxAgeMs) => role(maxAgeMs) == Some(expected),
    isCategory: (category, maxAgeMs) =>
      definition(maxAgeMs)->Option.mapOr(false, value => (value.category :> string) == category),
    hasCapability: (capability, maxAgeMs) =>
      definition(maxAgeMs)->Option.mapOr(false, value =>
        value.capabilities->Array.some(item => (item :> string) == capability)
      ),
  }
  freeze(
    withReference(methods, {reference: {get: reference, enumerable: true, configurable: true}}),
  )
}
