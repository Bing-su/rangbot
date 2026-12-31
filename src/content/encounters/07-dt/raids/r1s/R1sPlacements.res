open EncounterDefinition
module Fight = R1sState

type event = {id: string, x: float, y: float, change: string}
type context = {state: Fight.state, event: event}
let isEnemy = ({event}: context) => RegExp.test(/^4[0-9a-f]{7}$/i, event.id)
let rememberPlacement = ({state, event}: context) => {
  // These mechanics use teleports, even when an actor later moves.
  let point: CompassGeometry.point = {x: event.x, y: event.y}
  {...state, placements: CombatContext.collect(state.placements, event.id, point)}
}

let clearPlacement = ({state, event}: context) =>
  state.placements->Dict.has(event.id)
    ? {...state, placements: CombatContext.remove(state.placements, event.id)}
    : state

let actorLifecycle = ({event}: context) => event.change == "Add" || event.change == "Remove"

let rules = [
  observeActor({
    id: "teleport-placement",
    eventKind: ActorSetPos,
    condition: isEnemy,
    updateState: rememberPlacement,
  }),
  observeActor({id: "placement-added", eventKind: AddedCombatant, updateState: clearPlacement}),
  observeActor({
    id: "placement-removed",
    eventKind: RemovedCombatant,
    updateState: clearPlacement,
  }),
  observeActor({
    id: "placement-memory-lifecycle",
    eventKind: CombatantMemory,
    condition: actorLifecycle,
    updateState: clearPlacement,
  }),
]
