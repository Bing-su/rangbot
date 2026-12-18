module Position = ActorPositionEvidence

type reference = {id: string, generation: Null.t<float>}

type actor = {
  id: option<string>,
  generation: option<float>,
  reference: Null.t<reference>,
  matches: string => bool,
  matchesReference: Null.t<reference> => bool,
}
type combatStart = {elapsedMs: float}
type world = {
  actor: option<string> => actor,
  actorPosition: Position.read,
  combatStart: unit => option<combatStart>,
}
type target
@unboxed type actorTarget = Reference(reference) | Id(string)
external asTarget: target => Nullable.t<actorTarget> = "%identity"

type options = {maxAgeMs: float, notBeforeMs?: float, required?: string}
type sample = {x: float, y: float, heading?: float, sampledAtMs: float}
type sampledAt = {sampledAtMs: float}
@val @scope("Object")
external datedSample: (dict<unit>, Position.position, sampledAt) => sample = "assign"
external querySample: PositionQueryFields.sample => sample = "%identity"
type outcome = PositionQueryFields.outcome
type request = PositionQueryFields.request

type timing = {maxAgeMs: float, timeoutMs: float}
type missingReason =
  | @as("invalidActor") InvalidActor
  | @as("actorChanged") ActorChanged
  | @as("unobserved") Unobserved
  | @as("invalidated") Invalidated
  | @as("stale") Stale
  | @as("beforeWindow") BeforeWindow
  | @as("heading") Heading

@tag("kind")
type result =
  | @as("available") Available({sample: sample})
  | @as("missing") Missing({reason: missingReason})

@module("#src/engine/ActorIdentity.res.js")
external sameActor: (option<string>, option<string>) => bool = "sameActor"

let inspectSamples = (view, id, options: options, query) => {
  let observation = view.actorPosition(id, {maxAgeMs: options.maxAgeMs})
  let kind = Position.kind(observation)
  let observed = if kind == "available" {
    let current = Position.observation(observation)
    Some(datedSample(Dict.make(), current.event, {sampledAtMs: current.elapsedMs}))
  } else {
    None
  }
  let queried =
    query
    ->PositionQueryFields.positions
    ->Option.flatMap(positions =>
      positions->Array.find(sample => sameActor(Some(id), Some(sample.actorId)))
    )
    ->Option.map(querySample)
  let notBefore = options.notBeforeMs->Option.getOr(0.0)
  let insideWindow = (sample: sample) => sample.sampledAtMs >= notBefore
  let usable = sample =>
    insideWindow(sample) && (options.required != Some("heading") || Option.isSome(sample.heading))
  switch (observed->Option.filter(usable), queried->Option.filter(usable)) {
  | (Some(observed), Some(queried)) if queried.sampledAtMs > observed.sampledAtMs =>
    Available({sample: queried})
  | (Some(chosen), _) | (None, Some(chosen)) => Available({sample: chosen})
  | (None, None) =>
    let sampleInWindow =
      observed->Option.mapOr(false, insideWindow) || queried->Option.mapOr(false, insideWindow)
    let reason = if sampleInWindow {
      Heading
    } else if Option.isSome(observed) || Option.isSome(queried) {
      BeforeWindow
    } else if kind == "stale" {
      Stale
    } else if kind == "invalidated" {
      Invalidated
    } else {
      Unobserved
    }
    Missing({reason: reason})
  }
}

let inspect = (view, target, options, query) => {
  let id = switch target {
  | Some(Reference(reference)) => Some(reference.id)
  | Some(Id(id)) => Some(id)
  | None => None
  }
  let actor = view.actor(id)
  switch (actor.id, target) {
  | (None, _) => Missing({reason: InvalidActor})
  | (Some(_), Some(Reference(reference))) if !actor.matchesReference(Null.make(reference)) =>
    Missing({reason: ActorChanged})
  | (Some(id), _) => inspectSamples(view, id, options, query)
  }
}

type inspectEvidence = (world, target, options, option<outcome>) => result

let inspectPositionEvidence: inspectEvidence = (view, target, options, query) =>
  inspect(view, target->asTarget->Nullable.toOption, options, query)

let available = result =>
  switch result {
  | Available({sample}) => Some(sample)
  | Missing(_) => None
  }

type getEvidence = (world, target, options, option<outcome>) => option<sample>

// Most mechanics need the sample. Diagnostics can also inspect the rejection reason.
let positionEvidence: getEvidence = (view, target, options, query) =>
  inspectPositionEvidence(view, target, options, query)->available

let inspectReference = (view, reference, options, query) =>
  inspect(
    view,
    reference->Null.toOption->Option.map(reference => Reference(reference)),
    options,
    query,
  )

let sample = (view, reference, options, query) =>
  inspectReference(view, reference, options, query)->available

type actorsForPosition = array<Null.t<reference>>

let missingPositionRequest = (view, references: actorsForPosition, evidence, timing): option<
  request,
> => {
  let missing = Set.make()
  let valid = references->Array.every(reference => {
    switch reference->Null.toOption {
    | None => false
    | Some(referenceValue) =>
      let actor = view.actor(Some(referenceValue.id))
      switch actor.id {
      | Some(id) if actor.matchesReference(reference) =>
        switch inspectSamples(view, id, evidence, None) {
        | Missing(_) => missing->Set.add(id)
        | Available(_) => ()
        }
        true
      | _ => false
      }
    }
  })
  if valid && missing->Set.size > 0 {
    let request: PositionQueryFields.byActors = {
      actorIds: missing->Set.values->Array.fromIterator,
      maxAgeMs: timing.maxAgeMs,
      timeoutMs: timing.timeoutMs,
    }
    // Keep optional wire fields absent until requested by the author.
    switch (evidence.notBeforeMs, evidence.required) {
    | (Some(start), Some("heading")) =>
      Some(PositionQueryFields.actors({...request, notBeforeMs: start, required: [Heading]}))
    | (Some(start), _) => Some(PositionQueryFields.actors({...request, notBeforeMs: start}))
    | (None, Some("heading")) => Some(PositionQueryFields.actors({...request, required: [Heading]}))
    | _ => Some(PositionQueryFields.actors(request))
    }
  } else {
    None
  }
}

type queryLookup = {
  sample: (world, Null.t<reference>, option<outcome>) => option<sample>,
  request: (world, Null.t<reference>) => option<request>,
}
type lookup = {
  sample: (world, target) => option<sample>,
  withQuery: timing => queryLookup,
}

@val @scope("Object") external snapshot: (dict<unit>, 'value) => 'value = "assign"

type createLookup = options => lookup

let positionLookup: createLookup = evidence => {
  let options = snapshot(Dict.make(), evidence)
  {
    sample: (world, actor) => positionEvidence(world, actor, options, None),
    withQuery: timing => {
      let budget = snapshot(Dict.make(), timing)
      {
        sample: (world, actor, reply) => sample(world, actor, options, reply),
        request: (world, actor) => missingPositionRequest(world, [actor], options, budget),
      }
    },
  }
}
