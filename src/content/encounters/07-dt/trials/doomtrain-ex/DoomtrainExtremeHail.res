open EncounterDefinition
module Data = DoomtrainExtremeState
module Geometry = DoomtrainGeometry

type memory = {...MemoryFields.event, id: string}
type memoryContext = {state: Data.state, event: memory}
let memoryFields = (event: memory) => (event :> MemoryFields.event)

let rotate8 = CompassGeometry.rotate8

let centerByCar = Map.fromArray([(Data.Car4, 250.0), (Data.Car6, 350.0)])
let centers = centerByCar->Map.values->Array.fromIterator

let hailWarning = ({state, event}: Data.moveContext): decision<Data.state> => {
  let next = {...state, hailArmed: false}
  let point: CompassGeometry.point = {x: event.x, y: event.y}
  let center = Geometry.hailCarCenter(point, centers, centerByCar->Map.get(state.phase))
  switch Geometry.hailLanding(state.hailLanding, state.hailMoves, center, point) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(landing) =>
    let durationMs = Geometry.hailDuration(state.hailMoves)
    let side = rotate8(Geometry.cardinalKey(landing), 4.0)
    {
      state: {...next, hailLanding: landing},
      alerts: [
        authoredAlert(
          "hailSafe",
          ~options={
            severity: Info,
            durationMs,
            values: dict{"side": side},
          },
        ),
      ],
    }
  }
}

let rules = [
  bindAbility({
    id: "arcane-revelation",
    eventKind: StartsUsing,
    match: {abilityId: One("B9A7")},
    updateState: ({state}: Data.context) => {
      ...state,
      hailActorId: Null.null,
      findingHailActor: true,
      hailLanding: N,
    },
  }),
  bindExecution({
    id: "hail-move-count",
    eventKind: ActionExecution,
    match: {abilityId: Many(Geometry.hailAbilityIds)},
    updateState: ({state, event}: Data.castContext) => {
      ...state,
      hailMoves: Geometry.countHailMoves(event.abilityId),
    },
  }),
  bindMemory({
    id: "hail-actor",
    eventKind: CombatantMemory,
    match: {change: One("Add")},
    condition: ({state, event}: memoryContext) =>
      state.findingHailActor &&
      event.id->String.startsWith("4") &&
      event->memoryFields->MemoryFields.memoryNpcId == Some("4A36"),
    updateState: ({state, event}: memoryContext) => {
      ...state,
      findingHailActor: false,
      hailActorId: Null.make(event.id),
    },
  }),
  bindExecution({
    id: "hail-stacks",
    eventKind: ActionExecution,
    match: {abilityId: One("B292")},
    updateState: ({state}: Data.context) => {...state, hailArmed: true},
  }),
  bindMotion({
    id: "hail-movement",
    eventKind: ActorMove,
    condition: ({state, event, world}: Data.moveContext) =>
      state.hailArmed &&
      state.hailActorId->Null.mapOr(false, id => world.actor(id).matches(event.id)),
    suppressMs: Computed(({state}: Data.moveContext) => Geometry.hailDuration(state.hailMoves)),
    postRun: hailWarning,
  }),
]
