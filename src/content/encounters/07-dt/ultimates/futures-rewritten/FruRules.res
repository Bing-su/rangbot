open EncounterDefinition
type decision = EncounterDefinition.decision<FruState.state>
let info: calloutOptions = {severity: Info}
let alert = (key): decision => {alerts: [authoredAlert(key)]}
let infoAlert = (key): decision => {alerts: [authoredAlert(key, ~options=info)]}
let alerts = (alerts): decision => {alerts: alerts}
let targetIs = (id, world: FruState.world) => world.player.matches(id)
let beforeExpiration = leadMs =>
  ({event}: FruState.context) => ReactionTiming.remaining(event.durationMs, leadMs)
type placementEvent = ActorSetPos
type placementObserver = {
  id: string,
  eventKind: placementEvent,
  condition: FruState.context => bool,
  updateState: FruState.context => FruState.state,
}
external bindSetPosition: placementObserver => trigger = "%identity"
external tetherSources: logRule<
  tetherEvent,
  tetherSourceMatch,
  FruState.context,
  FruState.state,
  option<decision>,
> => trigger = "%identity"
type defeatEvent = WasDefeated
type defeatMatch = {target: string}
external bindDefeat: decisionRule<
  defeatEvent,
  defeatMatch,
  FruState.context,
  FruState.state,
> => trigger = "%identity"
external effectDecision: logRule<
  effectEvent,
  effectMatch,
  'context,
  FruState.state,
  option<decision>,
> => trigger = "%identity"
external tetherDecision: logRule<
  tetherEvent,
  tetherMatch,
  FruState.context,
  FruState.state,
  option<decision>,
> => trigger = "%identity"
