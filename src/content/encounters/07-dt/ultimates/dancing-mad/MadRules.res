open EncounterDefinition
type decision = EncounterDefinition.decision<MadState.state>
let info: calloutOptions = {severity: Info}
let alert = (key): decision => {alerts: [authoredAlert(key)]}
let infoAlert = (key): decision => {alerts: [authoredAlert(key, ~options=info)]}
let alerts = (alerts): decision => {alerts: alerts}
let castTime = ({event}: MadState.context) => event.castTimeMs
let beforeExpiration = leadMs =>
  ({event}: MadState.context) => ReactionTiming.remaining(event.durationMs, leadMs)
let beforeCastEnds = leadMs =>
  ({event}: MadState.context) => ReactionTiming.remaining(event.castTimeMs, leadMs)
let numeric = value => Numeric(Int.toFloat(value))
external effectDecision: logRule<
  effectEvent,
  effectMatch,
  'context,
  MadState.state,
  option<decision>,
> => trigger = "%identity"
external tetherDecision: logRule<
  tetherEvent,
  tetherMatch,
  'context,
  MadState.state,
  option<decision>,
> => trigger = "%identity"

type effectObserver<'result> = {
  id: string,
  eventKind: effectEvent,
  condition: MadState.context => bool,
  postRun: MadState.context => 'result,
}
external observeEffect: effectObserver<'result> => trigger = "%identity"
external castExtraDecision: logRule<
  castExtraEvent,
  castExtraMatch,
  'context,
  MadState.state,
  option<decision>,
> => trigger = "%identity"
type memoryResult<'result> = {
  id: string,
  eventKind: memoryRuleEvent,
  condition: MadState.context => bool,
  delayMs?: interval<MadState.context>,
  suppressMs?: interval<MadState.context>,
  task?: pendingTask<MadState.context>,
  postRun: MadState.context => 'result,
}
external observeMemory: memoryResult<'result> => trigger = "%identity"
external captureTether: positionRule<
  tetherEvent,
  tetherMatch,
  'context,
  MadState.state,
  option<decision>,
  'capture,
> => trigger = "%identity"
type instancedEffect<'result> = {
  ...logRule<effectEvent, effectMatch, MadState.context, MadState.state, 'result>,
  instance: MadState.event => string,
}
external instanceEffect: instancedEffect<'result> => trigger = "%identity"
