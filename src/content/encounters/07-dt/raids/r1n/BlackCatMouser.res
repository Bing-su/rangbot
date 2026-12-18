open EncounterDefinition

type actor = {id: string}
type movement = {id: string, x: float, y: float}
type attempt = {sourceId: string}
type memory = {id: string, change: string}
type trackedMovement = {event: movement}
type memoryContext = {event: memory}
type local = {tile?: string}
type localContext = {localState: local}
type clear = {localState: local, cancelTasks: bool}

type movementRule = {
  condition: trackedMovement => bool,
  instance: movement => string,
  preRun: trackedMovement => local,
}
type castRule = {
  match: castMatch,
  instance: attempt => string,
  delayMs: float,
  postRun: localContext => decision<dict<unit>>,
}
type clearRule = {instance: actor => string, postRun: unit => clear}
type resetRule = {
  condition: memoryContext => bool,
  instance: memory => string,
  postRun: unit => clear,
}
type members = {
  @as("ActorSetPos") move: movementRule,
  @as("StartsUsing") cast: castRule,
  @as("AddedCombatant") spawn: clearRule,
  @as("RemovedCombatant") despawn: clearRule,
  @as("CombatantMemory") memory: resetRule,
}
type group = {id: string, eventGroup: string, events: members}
external grouped: group => trigger = "%identity"

let teleportTile = (x, y) =>
  if CompassGeometry.absolute(y -. 105.0) >= 1.0 {
    ""
  } else if CompassGeometry.absolute(x -. 95.0) < 1.0 {
    "SW"
  } else if CompassGeometry.absolute(x -. 105.0) < 1.0 {
    "SE"
  } else {
    ""
  }

let clear = () => {localState: {}, cancelTasks: true}

let advise = ({localState}: localContext): decision<dict<unit>> =>
  switch localState.tile {
  | Some("SW") | Some("SE") =>
    let key = localState.tile == Some("SW") ? "mouserStay" : "mouserReturn"
    {alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 11000.0})]}
  | _ => {diagnostic: InsufficientEvidence}
  }

// Mouser remembers the teleport tile. Ordinary movement cannot replace it.
let rule = {
  let lifecycle: clearRule = {instance: event => event.id, postRun: clear}
  grouped({
    id: "mouser",
    eventGroup: "mouser",
    events: {
      move: {
        condition: ({event}) => EncounterActors.isNpc(event.id),
        instance: event => event.id,
        preRun: ({event}) => {tile: teleportTile(event.x, event.y)},
      },
      cast: {
        match: {abilityId: One("996B")},
        instance: event => event.sourceId,
        delayMs: 200.0,
        postRun: advise,
      },
      spawn: lifecycle,
      despawn: lifecycle,
      memory: {
        condition: ({event}) => event.change == "Add" || event.change == "Remove",
        instance: event => event.id,
        postRun: clear,
      },
    },
  })
}
