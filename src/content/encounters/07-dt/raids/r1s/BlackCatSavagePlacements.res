open EncounterDefinition
module Fight = BlackCatSavageState

type event = {id: string, x: float, y: float, change: string}
type context = {state: Fight.state, event: event}
let isEnemy = ({event}: context) => RegExp.test(/^4[0-9a-f]{7}$/i, event.id)
let rememberPlacement = ({state, event}: context) => {
  // These mechanics use teleports, even when an actor later moves.
  let placements = Dict.copy(state.placements)
  placements->Dict.set(event.id, {x: event.x, y: event.y})
  {...state, placements}
}

let clearPlacement = ({state, event}: context) =>
  switch state.placements->Dict.get(event.id) {
  | Some(_) =>
    let placements = Dict.copy(state.placements)
    placements->Dict.delete(event.id)
    {...state, placements}
  | None => state
  }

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
