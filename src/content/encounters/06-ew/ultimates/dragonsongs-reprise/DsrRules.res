open EncounterDefinition
type decision = EncounterDefinition.decision<DsrState.state>
let info: calloutOptions = {severity: Info}
let alert = (key): decision => {alerts: [authoredAlert(key)]}
let infoAlert = (key): decision => {alerts: [authoredAlert(key, ~options=info)]}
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
