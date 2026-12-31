open EncounterDefinition
let darkWaterId = "99D"
let darkWater: effectMatch = {effectId: One(darkWaterId)}
type decision = EncounterDefinition.decision<FruState.state>
let alerts = (alerts): decision => {alerts: alerts}
type defeatEvent = WasDefeated
type defeatMatch = {target: string}
external bindDefeat: decisionRule<
  defeatEvent,
  defeatMatch,
  FruState.context,
  FruState.state,
> => trigger = "%identity"
