module Routed = RoutedSession
module Frame = SessionFrame

type route = {id: string, zoneIds?: array<string>, encounter: unknown}
type schema
type emptyEncounter = {zoneId: string}
type errorOptions = {cause: unknown}
@module("./session/SessionCodecs.res.js") external routeSchema: schema = "routeSchema"
@send external validateRoute: (schema, route) => route = "parse"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
@val external stringify: unknown => string = "String"
@new external routeError: (string, errorOptions) => JsError.t = "Error"
external raw: 'value => unknown = "%identity"

let prepare = entries => {
  let invocationOffset = ref(0.0)
  let prepared = entries->Array.map(route => {
    try {
      let entry = validateRoute(routeSchema, route)
      let initialSession = CombatSession.create(entry.encounter, None)
      let encounter = initialSession.Frame.encounter
      let prepared: Routed.preparedRoute = {
        encounter,
        initialSession,
        id: entry.id,
        zoneIds: entry.zoneIds->Option.getOr([encounter.zoneId]),
        invocationOffset: invocationOffset.contents,
      }
      invocationOffset :=
        invocationOffset.contents +. encounter.encounterLogRules->Array.length->Int.toFloat
      prepared
    } catch {
    | JsExn(error) =>
      let cause = raw(error)
      let detail = error->JsExn.message->Option.getOr(stringify(cause))
      JsError.throw(routeError(route.id ++ ": " ++ detail, {cause: cause}))
    | error =>
      let cause = raw(error)
      JsError.throw(routeError(route.id ++ ": " ++ stringify(cause), {cause: cause}))
    }
  })
  let ids = prepared->Array.map(entry => entry.Routed.id)->Set.fromArray
  if (
    ids->Set.size != prepared->Array.length ||
      prepared->Array.some(entry => entry.Routed.zoneIds->Array.includes("0"))
  ) {
    JsError.throwWithMessage("Encounter IDs must be unique and territory IDs nonzero")
  }
  freeze(prepared)
}

let empty: emptyEncounter = {zoneId: "0"}
let createPrepared = (entries, sourceId, context): Routed.state => {
  let source = InputAdapter.create(raw(empty), sourceId, context)
  {
    sourceId: source.sourceId,
    session: source.session,
    sourceSession: source.session,
    entries,
    sessions: [],
    selectedId: None,
    clearedContentIds: [],
    timelineDiagnostics: [],
  }
}
let create = (routes, sourceId, context) => createPrepared(prepare(routes), sourceId, context)

type create = (array<route>, string, option<ReplayRecording.context>) => Routed.state
type createPrepared = (
  Routed.preparedRoutes,
  string,
  option<ReplayRecording.context>,
) => Routed.state
type timeline = (Routed.state, option<RoutedTimeline.options>) => RoutedTimeline.view

type api = {
  prepare: array<route> => Routed.preparedRoutes,
  createPrepared: createPrepared,
  create: create,
  step: (Routed.state, unknown) => Routed.stepResult,
  timeline: timeline,
  setContext: (Routed.state, ReplayRecording.context) => Routed.state,
}
external timelineProjection: Routed.state => RoutedTimeline.state = "%identity"

let router: api = {
  prepare,
  createPrepared,
  create,
  step: Routed.step,
  timeline: (state, options) => RoutedTimeline.routeTimeline(timelineProjection(state), options),
  setContext: Routed.updateContext,
}
let contentOwner = RoutedTimeline.contentOwner
