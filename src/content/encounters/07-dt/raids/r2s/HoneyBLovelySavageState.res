type target = {id: string, name: string}
type venom = {alpha: array<Null.t<target>>, beta: array<Null.t<target>>}
type state = {
  beat: Null.t<int>,
  oneHeartStart: bool,
  tankTargets: array<string>,
  spreadTargets: array<string>,
  stored: Null.t<string>,
  poison: Null.t<string>,
  venom: venom,
}
type event = {
  abilityId: string,
  targetId: string,
  target: string,
  effectId: string,
  durationMs: float,
}
type player = {matches: option<string> => bool}
type world = {player: player}
type context = {state: state, event: event, world: world}

let initialState = () => {
  beat: Null.null,
  oneHeartStart: false,
  tankTargets: [],
  spreadTargets: [],
  stored: Null.null,
  poison: Null.null,
  venom: {
    alpha: [Null.null, Null.null, Null.null, Null.null],
    beta: [Null.null, Null.null, Null.null, Null.null],
  },
}
let personal = ({event, world}: context) => world.player.matches(Some(event.targetId))
