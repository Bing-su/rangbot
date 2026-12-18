open TimelineScopes

type timedEntry = {
  joinedChoiceId: option<string>,
  phaseIndex: int,
  afterMs: float,
  entrySyncs: array<signal>,
}
type timeline = {
  choices: array<TimelineExpansion.choiceTopology>,
  events: array<event>,
  syncs: array<timedSignal>,
  lifecycle: dict<array<signal>>,
  name: string,
  phases: array<phase>,
  version: int,
  scheduledPhases: dict<timedEntry>,
}

let scopeDocument = (timeline: timeline) => (timeline :> document)

type eventDefinition = {event: event, phase: option<phase>}

let scopeEvents = (scope: documentScope): array<event> =>
  switch scope {
  | Fight({body}) => body.events
  | Phase({body}) => body.events
  | Sequence({body}) => body.events
  | Option({body}) => body.events
  | Merge({body}) => body.events
  | Loop({body}) => body.loopEvents
  | Branch(_) => []
  }

let owningPhase = scope =>
  switch scope {
  | Fight(_) => None
  | Phase({phase})
  | Sequence({phase})
  | Option({phase})
  | Merge({phase})
  | Loop({phase})
  | Branch({phase}) =>
    Some(phase)
  }

let eventDefinitions = document =>
  document
  ->scopeDocument
  ->timelineScopes
  ->Array.flatMap(scope => {
    let phase = owningPhase(scope)
    scope->scopeEvents->Array.map(event => {event, phase})
  })

let definitions = document => document->scopeDocument->timelineScopes->Array.flatMap(scopeEvents)

type label = {id: string, name: string}

type displayOption = TimelineExpansion.optionName
type displayChoice = TimelineExpansion.choiceTopology
let choices = (timeline: timeline) => timeline.choices

let addLabel = (labels: array<label>, id, name) =>
  name->Option.forEach(name => labels->Array.push({id, name}))

let displayLabels = document => {
  let scopes = document->scopeDocument->timelineScopes
  let labels =
    scopes
    ->Array.flatMap(scopeEvents)
    ->Array.filter(event => event.visible)
    ->Array.map((event): label => {
      id: event.id,
      name: event.name,
    })
  scopes->Array.forEach(scope =>
    switch scope {
    | Phase({body}) => addLabel(labels, body.id, body.name)
    | Option({body}) => addLabel(labels, body.id, body.name)
    | _ => ()
    }
  )
  document
  ->choices
  ->Array.forEach(choice =>
    choice.options->Array.forEach(option => addLabel(labels, option.id, option.name))
  )
  labels
}

type eventIndex = Map.t<string, event>

type weakMap<'key, 'value>
@new external makeCache: unit => weakMap<'key, 'value> = "WeakMap"
@send external getCached: (weakMap<'key, 'value>, 'key) => option<'value> = "get"
@send external cache: (weakMap<'key, 'value>, 'key, 'value) => unit = "set"

let documentEvents = makeCache()

let byId = (document): eventIndex =>
  switch documentEvents->getCached(document) {
  | Some(events) => events
  | None =>
    let events = Map.make()
    definitions(document)->Array.forEach(event => events->Map.set(event.id, event))
    documentEvents->cache(document, events)
    events
  }

let lifecycle = (timeline: timeline) => timeline.lifecycle
let fightSyncs = (timeline: timeline) => timeline.syncs

let appendScopeSignals = (result, triggers, syncs) => {
  triggers->Array.forEach(trigger => result->Array.push(trigger))
  syncs->Array.forEach(sync => result->Array.push(sync.signal))
}

let signals = document => {
  let inputs = document->lifecycle->Dict.valuesToArray->Array.flat
  document->fightSyncs->Array.forEach(sync => inputs->Array.push(sync.signal))
  let scopes = document->scopeDocument->timelineScopes
  scopes->Array.forEach(scope =>
    switch scope {
    | Phase({body}) => appendScopeSignals(inputs, body.enter, body.syncs)
    | Sequence({body}) => appendScopeSignals(inputs, body.on, body.syncs)
    | Option({body}) => appendScopeSignals(inputs, body.conditions, body.syncs)
    | Merge({body}) => appendScopeSignals(inputs, body.conditions, body.syncs)
    | Loop({body}) => appendScopeSignals(inputs, body.until, body.loopSyncs)
    | Branch(_) | Fight(_) => ()
    }
  )
  // Keep scope signals ahead of the event signals in the registration order.
  scopes->Array.forEach(scope =>
    scope
    ->scopeEvents
    ->Array.forEach(event => event.syncs->Array.forEach(sync => inputs->Array.push(sync)))
  )
  inputs
}

type bindingKind = | @as("timelineCue") TimelineCue
type selector = {eventId: array<string>, kind: array<bindingKind>}
type binding = {id: string, beforeMs: float, on: selector}
type bindings = array<binding>

// Validate all definitions with this ID, including inactive paths.
let validateBindings = (document, bindings: bindings) => {
  let events = definitions(document)
  let ids = Set.make()
  bindings->Array.forEach(binding => {
    if ids->Set.has(binding.id) {
      JsError.throwWithMessage("Duplicate timeline binding: " ++ binding.id)
    }
    ids->Set.add(binding.id)
    binding.on.eventId->Array.forEach(eventId => {
      let matching = events->Array.filter(event => event.id == eventId)
      if matching->Array.length == 0 {
        JsError.throwWithMessage("Unknown timeline event in " ++ binding.id ++ ": " ++ eventId)
      }
      matching->Array.forEach(
        definition => {
          let dueMs = definition.atMs -. binding.beforeMs
          if definition.shared && dueMs < definition.selectionEndMs->Option.getOr(0.0) {
            JsError.throwWithMessage("Shared cue precedes choice selection close: " ++ eventId)
          }
          if dueMs < 0.0 {
            JsError.throwWithMessage(
              "Timeline lead precedes scope activation: " ++ binding.id ++ "/" ++ eventId,
            )
          }
        },
      )
    })
  })
}

@module("zod") @scope("z")
external tuple: array<ZodSchema.t<'value>> => ZodSchema.t<array<'value>> = "tuple"
@send
external rest: (ZodSchema.t<array<'value>>, ZodSchema.t<'value>) => ZodSchema.t<array<'value>> =
  "rest"
@val @scope("Number") external safeMaximum: float = "MAX_SAFE_INTEGER"

let oneOrMany = schema => {
  open ZodSchema
  union([schema->transform(value => [value]), tuple([schema])->rest(schema)])
}
let bindingsSchema = {
  open ZodSchema
  let name = text()->minText(1)
  let selector: t<selector> = strict({
    "eventId": oneOrMany(name),
    "kind": oneOrMany(literal(TimelineCue)),
  })
  let binding: t<binding> = strict({
    "id": name,
    "beforeMs": finiteNumber()->integral->nonnegativeFloat->maxFloat(safeMaximum),
    "on": selector,
  })
  binding->array
}

let readBindings = (document, input) => {
  let bindings = ZodSchema.parse(bindingsSchema, input)
  validateBindings(document, bindings)
  bindings
}

type read = (timeline, array<unknown>) => bindings

type planApi = {
  byId: timeline => eventIndex,
  definitions: timeline => array<event>,
  displayLabels: timeline => array<label>,
  eventDefinitions: timeline => array<eventDefinition>,
  read: read,
  signals: timeline => array<signal>,
}

let timelinePlan: planApi = {
  byId,
  definitions,
  displayLabels,
  eventDefinitions,
  read: readBindings,
  signals,
}
