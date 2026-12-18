open EncounterDefinition

type state = LindwurmState.state
type result = option<decision<state>>

type grouped<'events> = {id: string, eventGroup: string, events: 'events}
external group: grouped<'events> => trigger = "%identity"

type instancedRule<'kind, 'match, 'context, 'event, 'result> = {
  ...logRule<'kind, 'match, 'context, state, 'result>,
  instance: 'event => string,
}
external instancedAbility: instancedRule<
  abilityEvent,
  castMatch,
  'context,
  'event,
  'result,
> => trigger = "%identity"
external instancedEffect: instancedRule<
  effectEvent,
  effectMatch,
  'context,
  'event,
  result,
> => trigger = "%identity"
external instancedMarker: instancedRule<
  markerEvent,
  markerMatch,
  'context,
  'event,
  result,
> => trigger = "%identity"

type localDecision<'local> = {...decision<state>, localState?: 'local}
type localRule<'kind, 'match, 'context, 'local> = {
  ...logRule<'kind, 'match, 'context, state, option<localDecision<'local>>>,
  initialLocalState: unit => 'local,
}
external localEffect: localRule<effectEvent, effectMatch, 'context, 'local> => trigger = "%identity"
external localAbility: localRule<abilityEvent, castMatch, 'context, 'local> => trigger = "%identity"

type positionEffect<'context, 'capture> = positionRule<
  effectEvent,
  effectMatch,
  'context,
  state,
  result,
  'capture,
>
external positionEffect: positionEffect<'context, 'capture> => trigger = "%identity"

type extendedAlert = {display?: bool, durationMs?: float}
@val @scope("Object")
external withAlertFields: (dict<unit>, authoredAlert, extendedAlert) => authoredAlert = "assign"
let hidden = alert => withAlertFields(Dict.make(), alert, {display: false})
type durationOverride = {durationMs: option<float>}
@val @scope("Object")
external withDuration: (dict<unit>, authoredAlert, durationOverride) => authoredAlert = "assign"
let withoutDuration = alert => withDuration(Dict.make(), alert, {durationMs: None})

let info: calloutOptions = {severity: Info}
let alert = (key): decision<state> => {alerts: [authoredAlert(key)]}
let infoAlert = (key): decision<state> => {alerts: [authoredAlert(key, ~options=info)]}
let insufficient: decision<state> = {diagnostic: InsufficientEvidence}

external effectDecision: logRule<effectEvent, effectMatch, 'context, state, result> => trigger =
  "%identity"
external tetherDecision: logRule<tetherEvent, tetherMatch, 'context, state, result> => trigger =
  "%identity"
external castExtraDecision: logRule<
  castExtraEvent,
  castExtraMatch,
  'context,
  state,
  result,
> => trigger = "%identity"
external instancedTether: instancedRule<
  tetherEvent,
  tetherMatch,
  'context,
  'event,
  result,
> => trigger = "%identity"
external localExtraControl: localRule<
  extraControl,
  extraControlMatch,
  'context,
  'local,
> => trigger = "%identity"
