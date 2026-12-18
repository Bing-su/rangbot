type march = {id: string, direction: string, endsMs: float}
type hydroCast = {actor: PositionEvidence.reference, abilityId: string}
type hydroRoute = (string, string, string)
type pendingHydro = {route: hydroRoute, expiresAtMs: float}
type claw = {side: string, atMs: float}
type state = {
  march: Null.t<march>,
  spinner: Null.t<string>,
  hydro: array<hydroCast>,
  hydroRepeatKnown: bool,
  pendingHydro: Null.t<pendingHydro>,
  tetra: array<string>,
  tetraResolved: bool,
  tetraAction: Null.t<string>,
  iceDartUntil: float,
  claw: Null.t<claw>,
  busters: dict<bool>,
}
type stateContext = {state: state}
type stateTime = {state: state, nowMs: float}
type ability = {abilityId: string}
type abilityContext = {state: state, event: ability, nowMs: float}
type effect = {effectId: string, targetId: string, durationMs: float}
type effectContext = {
  state: state,
  event: effect,
  world: EncounterDefinition.targetWorld,
  nowMs: float,
}
type personal = {
  state: state,
  event: EncounterDefinition.targetEvent,
  world: EncounterDefinition.targetWorld,
  nowMs: float,
}

let initialState = (): state => {
  march: Null.null,
  spinner: Null.null,
  hydro: [],
  hydroRepeatKnown: false,
  pendingHydro: Null.null,
  tetra: [],
  tetraResolved: false,
  tetraAction: Null.null,
  iceDartUntil: 0.0,
  claw: Null.null,
  busters: Dict.make(),
}

let onEffectTarget = ({event, world}: effectContext) =>
  EncounterDefinition.isTarget({event: {targetId: event.targetId}, world})
