open EncounterDefinition

type state = R12sState.state
type result = option<decision<state>>

type localDecision<'local> = {...decision<state>, localState?: 'local}
type localRule<'kind, 'match, 'local> = {
  ...logRule<'kind, 'match, R12sState.local<'local>, state, option<localDecision<'local>>>,
  initialLocalState: unit => 'local,
}
external localEffect: localRule<effectEvent, effectMatch, 'local> => trigger = "%identity"
external localExecution: localRule<executionEvent, executionMatch, 'local> => trigger = "%identity"

type extendedAlert = {display?: bool, durationMs?: float}
@val @scope("Object")
external withAlertFields: (dict<unit>, authoredAlert, extendedAlert) => authoredAlert = "assign"
let hidden = alert => withAlertFields(Dict.make(), alert, {display: false})
type durationOverride = {durationMs: option<float>}
@val @scope("Object")
external withDuration: (dict<unit>, authoredAlert, durationOverride) => authoredAlert = "assign"
let withoutDuration = alert => withDuration(Dict.make(), alert, {durationMs: None})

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
