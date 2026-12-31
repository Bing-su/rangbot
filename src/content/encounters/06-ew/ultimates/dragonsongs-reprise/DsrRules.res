open EncounterDefinition
type decision = EncounterDefinition.decision<DsrState.state>
let alerts = (alerts): decision => {alerts: alerts}
let castTime = ({event}: DsrState.context) => event.castTimeMs
let duration = ({event}: DsrState.context) => event.durationMs

type toggleMatch = {toggle: abilities}
external positionToggle: positionRule<
  nameToggle,
  toggleMatch,
  'context,
  DsrState.state,
  decision,
  'capture,
> => trigger = "%identity"
