module Input = CombatInputFixture
module Driver = EncounterDriver

let registration = id =>
  EncounterRegistry.registry
  ->Array.find(entry => entry.EncounterRegistry.id == id)
  ->Option.getOrThrow(~message="Missing encounter registration " ++ id)
let createDriver = (registration: EncounterRegistry.registration, id, language, options) =>
  Driver.create(
    {encounter: EncounterCompiler.unknown(registration.encounter)},
    id,
    language,
    options,
  )
let start = (registration, id, zone, language) => {
  let run = createDriver(registration, id, language, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, zone)))->ignore
  run
}
external nativeTimeline: SessionTimelineCues.frame => TimelineState.frame = "%identity"
let timelineFrame = (state: SessionFrame.t) =>
  state.structured->Option.map(timeline => nativeTimeline(timeline.frame))
let observedPhase = state =>
  state->timelineFrame->Option.flatMap(frame => frame.TimelineState.phaseId)
let running = state => state->timelineFrame->Option.map(frame => frame.TimelineState.running)
let remaining = (run: Driver.driver, suffix) =>
  run.upcoming()
  ->Array.find(row => row.id->String.endsWith(suffix))
  ->Option.map(row => row.remainingMs)
let translatedMessage = (instance, key, options) =>
  switch ContentRuntime.translate(instance, key, options) {
  | Translated({text}) => Some(text)
  | Missing(_) => None
  }
let translated = (instance, key, values) =>
  translatedMessage(instance, key, Some({values: ?values}))
let check = (encounter, title, run) => Vitest.verify(encounter ++ " " ++ title, run)
let checkAsync = (encounter, title, run) => Vitest.verifyAsync(encounter ++ " " ++ title, run)
let equal = (actual, expected) => actual->Vitest.expect->Vitest.equal(expected)
let partial = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
@get external renderValues: SessionFrame.alert => option<ContentRuntime.values> = "values"
let alertValues = (alert: option<SessionFrame.alert>) => alert->Option.flatMap(renderValues)

@module("vite-plus/test") @scope("expect")
external someObject: 'value => unknown = "objectContaining"
let at = (values, index) =>
  values->Array.get(index)->Option.getOrThrow(~message="Missing test observation")

@get external inputKind: Driver.fixture => string = "kind"
@val @scope("Object")
external withSourceId: (dict<unit>, 'fields, Driver.fixture) => unknown = "assign"

let routedInput = (sourceId, input) =>
  if inputKind(input) == "log" {
    withSourceId(dict{}, {"sourceId": sourceId, "imported": false}, input)
  } else {
    withSourceId(dict{}, {"sourceId": sourceId}, input)
  }
