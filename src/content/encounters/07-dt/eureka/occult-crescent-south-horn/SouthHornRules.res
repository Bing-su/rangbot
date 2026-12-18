open EncounterDefinition

type state = SouthHornState.state
type result = option<decision<state>>
type cue<'value> = {
  messageKey: string,
  severity?: severity,
  speechKey?: string,
  values?: dict<'value>,
}
external rawCue: cue<'value> => authoredAlert = "%identity"
let info: calloutOptions = {severity: Info}
let insufficient: decision<state> = {diagnostic: InsufficientEvidence}
let alert = (key): decision<state> => {alerts: [authoredAlert(key)]}
let infoAlert = (key): decision<state> => {alerts: [authoredAlert(key, ~options=info)]}

external castDecision: positionRule<
  abilityEvent,
  castMatch,
  'context,
  state,
  result,
  'capture,
> => trigger = "%identity"
type phaseMarker = {markerId: abilities, phase: abilities}
external phaseMarker: positionRule<
  markerEvent,
  phaseMarker,
  'context,
  state,
  result,
  'capture,
> => trigger = "%identity"
external positionTetherDecision: positionRule<
  tetherEvent,
  tetherMatch,
  'context,
  state,
  result,
  'capture,
> => trigger = "%identity"
external effectDecision: logRule<effectEvent, effectMatch, 'context, state, result> => trigger =
  "%identity"
external tetherDecision: logRule<tetherEvent, tetherMatch, 'context, state, result> => trigger =
  "%identity"

let beforeCastEnds = leadMs =>
  ({event}: SouthHornState.context) => ReactionTiming.remaining(event.castTimeMs, leadMs)

external capturedSources: positionRule<
  abilityEvent,
  abilitySourceMatch,
  'context,
  state,
  result,
  'capture,
> => trigger = "%identity"

type abilityExtraMatch = {id: string, dataFlag: int}
external abilityExtraDecision: logRule<
  castExtraEvent,
  abilityExtraMatch,
  'context,
  state,
  result,
> => trigger = "%identity"

type rawAlert<'values> = {
  messageKey: string,
  severity: severity,
  durationMs: float,
  values: 'values,
}
external rawAlert: rawAlert<'values> => authoredAlert = "%identity"
external values: dict<'value> => dict<string> = "%identity"

external executionSources: decisionRule<
  executionEvent,
  abilitySourceMatch,
  'context,
  state,
> => trigger = "%identity"
