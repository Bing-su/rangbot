open EncounterDefinition

type decision = EncounterDefinition.decision<TopState.state>
let info: calloutOptions = {severity: Info}
let alert = (key): decision => {alerts: [authoredAlert(key)]}
let infoAlert = (key): decision => {alerts: [authoredAlert(key, ~options=info)]}
let alerts = (alerts): decision => {alerts: alerts}
let castTime = ({event}: TopState.context) => event.castTimeMs
let beforeExpiration = leadMs =>
  ({event}: TopState.context) => ReactionTiming.remaining(event.durationMs, leadMs)
let numeric = value => Numeric(Int.toFloat(value))

type diagnostic =
  | @as("partySynergy.weapons") PartySynergyWeapons
  | @as("waveCannon.positions") WaveCannonPositions
  | @as("waveCannon.rotation") WaveCannonRotation
  | @as("omega.clones") OmegaClones
  | @as("sigma.position") SigmaPosition
  | @as("sigma.weapon") SigmaWeapon
external check: diagnostic => EncounterDefinition.diagnostic = "%identity"
let diagnostic = (key): decision => {diagnostic: check(key)}
let actorRequest = actorIds =>
  PositionQueryFields.actors({actorIds, maxAgeMs: 1000.0, timeoutMs: 500.0})
