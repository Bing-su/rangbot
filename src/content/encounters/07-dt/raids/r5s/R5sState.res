module Compass = CompassGeometry
type cleave = {id: string, heading: Compass.logCoordinate}
type state = {
  firstDeepCut: Null.t<string>,
  record: Null.t<string>,
  nextAlphaMerge: Null.t<string>,
  fever: array<string>,
  hustle: array<cleave>,
  hustleWave: Null.t<int>,
}
type event = {
  abilityId: string,
  targetId: string,
  durationMs: float,
  heading?: Compass.logCoordinate,
}
type player = {matches: string => bool}
type world = {player: player, combatStart: unit => option<PositionEvidence.combatStart>}
type context = {state: state, event: event, world: world}
let initialState = () => {
  firstDeepCut: Null.null,
  record: Null.null,
  nextAlphaMerge: Null.null,
  fever: [],
  hustle: [],
  hustleWave: Null.null,
}
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let boss = "Dancing Green"
