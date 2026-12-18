open EncounterDefinition

type state = SouthHornState.state
type result = option<decision<state>>
let info: calloutOptions = {severity: Info}
let insufficient: decision<state> = {diagnostic: InsufficientEvidence}
let alert = (key): decision<state> => {alerts: [authoredAlert(key)]}
let infoAlert = (key): decision<state> => {alerts: [authoredAlert(key, ~options=info)]}

type phaseMarker = {markerId: abilities, phase: abilities}
external phaseMarker: positionRule<
  markerEvent,
  phaseMarker,
  'context,
  state,
  result,
  'capture,
> => trigger = "%identity"

let beforeCastEnds = leadMs =>
  ({event}: SouthHornState.context) => ReactionTiming.remaining(event.castTimeMs, leadMs)

type abilityExtraMatch = {id: string, dataFlag: int}
external abilityExtraDecision: logRule<
  castExtraEvent,
  abilityExtraMatch,
  'context,
  state,
  result,
> => trigger = "%identity"
