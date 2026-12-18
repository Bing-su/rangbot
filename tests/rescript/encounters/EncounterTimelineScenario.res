include EncounterScenario
type setup = {driver: Driver.driver, catalogs: ContentCatalog.catalogs}

@module("vite-plus/test") @scope("expect")
external someArray: array<'value> => unknown = "arrayContaining"
@send external toContainEqual: (Vitest.matcher, 'value) => unit = "toContainEqual"
@get external negate: Vitest.matcher => Vitest.matcher = "not"
let contains = (actual, expected) => actual->Vitest.expect->toContainEqual(expected)
let excludes = (actual, expected) => actual->Vitest.expect->negate->toContainEqual(expected)
let different = (actual, expected) => actual->Vitest.expect->negate->Vitest.equal(expected)
type document = {plan: TimelinePlan.timeline, phases: array<TimelineScopes.phase>}
let readDocument = source => {
  let plan = TimelineDocument.read(Text(source))
  {plan, phases: plan->TimelinePlan.scopeDocument->TimelineScopes.phases}
}
let createTimeline = document => TimelineRuntime.create(document.plan, None, None)
let translatedTimeline = (instance, key, options) =>
  switch ContentRuntime.translateTimeline(instance, key, options) {
  | Translated({text}) => Some(text)
  | Missing(_) => None
  }
let timelineById = document => TimelinePlan.byId(document.plan)
let displayProjection = TimelineDisplay.displayProjection

external visibleAlert: AlertPresentation.alert => SessionFrame.alert = "%identity"
external forPresentation: array<SessionFrame.alert> => array<AlertPresentation.alert> = "%identity"
external presentationChange: array<SessionFrame.alertChange> => array<AlertPresentation.change> =
  "%identity"
type presentation = {visible: array<SessionFrame.alert>}
let presentAlerts = (alerts, changes): presentation => {
  let result = AlertPresentation.presentAlerts(forPresentation(alerts), presentationChange(changes))
  {visible: result.visible->Array.map(visibleAlert)}
}

@send external matchText: (Vitest.matcher, RegExp.t) => unit = "toMatch"
@val @scope("Object") external hasProperty: ('value, string) => bool = "hasOwn"
@send external hex: (float, @as(16) _) => string = "toString"
let expectMatch = (text, pattern) => text->Option.getOrThrow->Vitest.expect->matchText(pattern)

@get external severity: SessionFrame.alert => string = "severity"
@get external duration: SessionFrame.alert => float = "durationMs"
