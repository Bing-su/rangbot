open EncounterDefinition
module Geometry = DoomtrainGeometry
type state = DoomtrainState.state
type stateContext = {state: state}
type ability = {abilityId: string}
type abilityContext = {state: state, event: ability}
type move = {id: string, x: float, y: float}
type actor = {id: option<string>, matches: string => bool}
type world = {actor: string => actor}
type moveContext = {state: state, event: move, world: world}
type memory = {...MemoryFields.event, id: string}
let asMemory = (event: memory) => (event :> MemoryFields.event)
type memoryContext = {state: state, event: memory, world: world}
let rotate8 = CompassGeometry.rotate8

let center = car =>
  switch car->Null.toOption {
  | Some(4) => Some(250.0)
  | Some(5) => Some(300.0)
  | _ => None
  }

let warnSafeSide = ({state, event}: moveContext): decision<state> => {
  let next = {...state, hailArmed: false}
  let point: CompassGeometry.point = {x: event.x, y: event.y}
  let y = Geometry.hailCarCenter(point, [250.0, 300.0], center(state.hailCar))
  let moves = state.hailMoveCount
  switch Geometry.hailLanding(state.hailLandingSide, moves, y, point) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(landing) =>
    let safe = rotate8(Geometry.cardinalKey(landing), 4.0)
    let durationMs = Geometry.hailDuration(moves)
    {
      state: {...next, hailLandingSide: landing},
      alerts: [
        authoredAlert(
          "hail." ++ safe,
          ~options={severity: Info, durationMs, countdownMs: durationMs},
        ),
      ],
    }
  }
}

let car = (id, eventKind, abilities, car) =>
  bindAbility({
    id,
    eventKind,
    match: {abilityId: abilities},
    updateState: ({state}: stateContext) => {...state, hailCar: Null.make(car)},
  })

let rules = [
  car("fourth-car", ActionEffect, Many(["B24C", "B24F"]), 4),
  car("fifth-car-cast", StartsUsing, One("B253"), 5),
  car("fifth-car-arrival", ActionEffect, One("B257"), 5),
  bindAbility({
    id: "arcane-revelation",
    eventKind: StartsUsing,
    match: {abilityId: One("B9A7")},
    updateState: ({state}: stateContext) => {
      ...state,
      hailActorId: Null.null,
      findingHailActor: true,
      hailLandingSide: N,
      hailMoveCount: Four,
    },
  }),
  onActionExecution(
    "hail-south",
    {abilityId: One("B258")},
    callout("hailSouth", ~options={severity: Info, durationMs: 8000.0, countdownMs: 8000.0}),
    ~suppressMs=9999000.0,
  ),
  bindExecution({
    id: "hail-move-count",
    eventKind: ActionExecution,
    match: {abilityId: Many(Geometry.hailAbilityIds)},
    updateState: ({state, event}: abilityContext) => {
      ...state,
      hailMoveCount: Geometry.countHailMoves(event.abilityId),
    },
  }),
  bindMemory({
    id: "hail-actor",
    eventKind: CombatantMemory,
    match: {change: One("Add")},
    condition: ({state, event}: memoryContext) =>
      state.findingHailActor &&
      event.id->String.startsWith("4") &&
      MemoryFields.memoryNpcId(asMemory(event)) == Some("4A36"),
    updateState: ({state, world, event}: memoryContext) => {
      ...state,
      hailActorId: world.actor(event.id).id->Null.fromOption,
      findingHailActor: false,
    },
  }),
  bindAbility({
    id: "hail-rearm",
    eventKind: StartsUsing,
    match: {abilityId: One("B25B")},
    delayMs: Fixed(1000.0),
    postRun: ({state}: stateContext) => {state: {...state, hailArmed: true}},
  }),
  bindMotion({
    id: "hail-movement",
    eventKind: ActorMove,
    condition: ({state, event, world}: moveContext) =>
      state.hailArmed &&
      state.hailActorId->Null.mapOr(false, id => world.actor(id).matches(event.id)),
    suppressMs: Computed(({state}: moveContext) => Geometry.hailDuration(state.hailMoveCount)),
    postRun: warnSafeSide,
  }),
]
