open EncounterDefinition

type state = SouthHornState.state
type result = option<decision<state>>
let insufficient: decision<state> = {diagnostic: InsufficientEvidence}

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
