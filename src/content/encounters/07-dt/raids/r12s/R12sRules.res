open EncounterDefinition

type state = R12sState.state
type result = option<decision<state>>

type localDecision<'local> = {...decision<state>, localState?: 'local}
type localRule<'kind, 'match, 'local> = {
  ...binding<
    'kind,
    'match,
    R12sState.local<'local>,
    state,
    option<localDecision<'local>>,
    warningOutput,
  >,
  initialLocalState: unit => 'local,
}

type extendedAlert = {display?: bool, durationMs?: float}
@val @scope("Object")
external withAlertFields: (dict<unit>, authoredAlert, extendedAlert) => authoredAlert = "assign"
let hidden = alert => withAlertFields(Dict.make(), alert, {display: false})
type durationOverride = {durationMs: option<float>}
@val @scope("Object")
external withDuration: (dict<unit>, authoredAlert, durationOverride) => authoredAlert = "assign"
let withoutDuration = alert => withDuration(Dict.make(), alert, {durationMs: None})

let reachHitSide = matchAbility([("B49A", #East), ("B49B", #West)])
let alphaChainId = "1291"
let insufficient: decision<state> = {diagnostic: InsufficientEvidence}

external localExtraControl: localRule<extraControl, extraControlMatch, 'local> => trigger =
  "%identity"

let requestPlayerPosition = (playerId, ~remainingMs=?) => {
  let limit = 1000.0
  let timeoutMs = remainingMs->Option.mapOr(limit, ms => min(limit, ms))
  switch playerId {
  | Some(id) if timeoutMs > 0.0 =>
    Some(PositionQueryFields.actors({actorIds: [id], maxAgeMs: 100.0, timeoutMs}))
  | _ => None
  }
}

// An input and its timer share the original log event. Only the timer has a message.
type capture<'message> = {message?: 'message}
type timedContext<'message> = {
  ...R12sState.context,
  capture: capture<'message>,
  clock: RuleTask.clock<'message>,
}
external localEffect: localRule<effectEvent, effectMatch, 'local> => trigger = "%identity"
type timer<'kind, 'match, 'message> = {
  id: string,
  eventKind: 'kind,
  match: 'match,
  instance?: R12sState.event => string,
  condition?: R12sState.context => bool,
  suppressMs?: interval<R12sState.context>,
  updateState?: R12sState.context => state,
  postRun: timedContext<'message> => option<Mechanic.Timed.timed<decision<state>, 'message>>,
}
external timedTether: timer<tetherEvent, tetherMatch, 'message> => trigger = "%identity"
external timedMarker: timer<markerEvent, markerMatch, 'message> => trigger = "%identity"

let finish = result => result->Option.map(decision => Mechanic.Timed.withTimers(decision, []))
let schedule = timers => Some(Mechanic.Timed.withTimers(({}: decision<state>), timers))
let contextOf = ({event, state, world, nowMs, context}: timedContext<_>): R12sState.context => {
  event,
  state,
  world,
  nowMs,
  context,
}
