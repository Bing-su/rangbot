open EncounterDefinition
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
