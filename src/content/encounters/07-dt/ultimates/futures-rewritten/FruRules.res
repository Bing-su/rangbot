open EncounterDefinition
type decision = EncounterDefinition.decision<FruState.state>
let info: calloutOptions = {severity: Info}
let alert = (key): decision => {alerts: [authoredAlert(key)]}
let infoAlert = (key): decision => {alerts: [authoredAlert(key, ~options=info)]}
let alerts = (alerts): decision => {alerts: alerts}
let targetIs = (id, world: FruState.world) => world.player.matches(id)
let beforeExpiration = leadMs =>
  ({event}: FruState.context) => ReactionTiming.remaining(event.durationMs, leadMs)
type defeatEvent = WasDefeated
type defeatMatch = {target: string}
external bindDefeat: decisionRule<
  defeatEvent,
  defeatMatch,
  FruState.context,
  FruState.state,
> => trigger = "%identity"
