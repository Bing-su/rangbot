type cloneSpot =
  | NW
  | NE
  | SW
  | SE
  | @as("center") Center
  | @as("unknown") Unknown

type cloneSpell = | @as("thunder") Thunder | @as("aero") Aero
type execution = {clearAtMs: float, resolved: bool}
type cloneWave = {
  spots: dict<cloneSpot>,
  aeroTethersAfterMs: Null.t<float>,
  tethers: dict<cloneSpell>,
  execute: Null.t<execution>,
}
type scaleSide = | @as("east") East | @as("west") West
type quasarWave = {
  startedAtMs: float,
  tethers: array<string>,
  earlySide: Null.t<scaleSide>,
  castHandled: bool,
}
type state = {
  clones: Null.t<cloneWave>,
  scaleBase: Null.t<float>,
  quasar: Null.t<quasarWave>,
}
type actor = {id: option<string>, generation: option<float>}
type world = {actor: string => actor}
type sourceEvent = {sourceId: string}
type stateContext = {state: state}
type stateTime = {state: state, nowMs: float}
type sourceContext = {state: state, event: sourceEvent, world: world, nowMs: float}

let sophia = "Sophia"
let initialState = (): state => {clones: Null.null, scaleBase: Null.null, quasar: Null.null}

let activeClones = (clones, nowMs) =>
  clones
  ->Null.toOption
  ->Option.filter(wave => !(wave.execute->Null.mapOr(false, execute => nowMs >= execute.clearAtMs)))
