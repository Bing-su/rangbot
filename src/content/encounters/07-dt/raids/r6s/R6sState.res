module Compass = CompassGeometry
type cloud = {id: string, angle: float, explosions: int, waitingForMove: bool}
type style = {red: string, blue: string, tetherCount: int}
type painting = {style: style, tethers: dict<string>}
type towers = FirstWave | SecondWave(array<string>) | Complete
type state = {
  tint: Null.t<string>,
  painting: Null.t<painting>,
  drawingPlacements: dict<Null.t<string>>,
  cloud: Null.t<cloud>,
  towers: towers,
}
type event = {
  abilityId: string,
  effectId: string,
  sourceId: string,
  targetId: string,
  target: string,
  id: string,
  location: string,
  change: string,
  durationMs: float,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
}
type jobDefinition = {combatRole: option<string>}
type job = {kind: string, definition: option<jobDefinition>}
type player = {matches: string => bool, role: unit => option<string>, job: unit => job}
type world = {player: player}
type context = {state: state, event: event, world: world}

let initialState = () => {
  tint: Null.null,
  painting: Null.null,
  drawingPlacements: Dict.make(),
  cloud: Null.null,
  towers: FirstWave,
}
let boss = "Sugar Riot"
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let center: Compass.point = {x: 100.0, y: 100.0}
