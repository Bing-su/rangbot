type state = {
  beat: Null.t<int>,
  oneHeartStart: bool,
  venom: array<EncounterDefinition.EffectReminder.recipient>,
}
type event = {
  abilityId: string,
  targetId: string,
  target: string,
  effectId: string,
  durationMs: float,
}
type player = {id: option<string>, matches: string => bool, matchesOptional: option<string> => bool}
type world = {player: player}
type context = {state: state, event: event, world: world}

let initialState = () => {
  beat: Null.null,
  oneHeartStart: false,
  venom: [],
}
let personal = ({event, world}: context) => world.player.matches(event.targetId)
