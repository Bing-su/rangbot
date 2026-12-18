type state = {
  beat: Null.t<int>,
  oneHeartStart: bool,
  tankTargets: TargetWindow.t,
  spreadTargets: TargetWindow.t,
  stored: Null.t<string>,
  poison: Null.t<string>,
  venom: array<EncounterDefinition.EffectReminder.recipient>,
}
type event = {
  abilityId: string,
  targetId: string,
  target: string,
  effectId: string,
  durationMs: float,
}
type player = {id: option<string>, matches: option<string> => bool}
type world = {player: player}
type context = {state: state, event: event, world: world}

let initialState = () => {
  beat: Null.null,
  oneHeartStart: false,
  tankTargets: TargetWindow.closed,
  spreadTargets: TargetWindow.closed,
  stored: Null.null,
  poison: Null.null,
  venom: [],
}
let personal = ({event, world}: context) => world.player.matches(Some(event.targetId))
