type event = LogInput.event

type receipt = {elapsedMs: float, sequence: float}

type actorChange =
  | Added(string)
  | MemoryAdded(string)
  | MemoryChanged(string)
  | Removed(string)

@val @scope("Object") external freeze: 'value => 'value = "freeze"
@get external actorId: event => string = "id"
@get external memoryChange: event => string = "change"

let actorChange = (event: event) =>
  switch event.kind {
  | "AddedCombatant" => Some(Added(actorId(event)))
  | "RemovedCombatant" => Some(Removed(actorId(event)))
  | "CombatantMemory" =>
    let id = actorId(event)
    switch memoryChange(event) {
    | "Add" => Some(MemoryAdded(id))
    | "Remove" => Some(Removed(id))
    | _ => Some(MemoryChanged(id))
    }
  | _ => None
  }

let replacedActor = event =>
  switch actorChange(event) {
  | Some(Added(id) | MemoryAdded(id) | Removed(id)) => Some(id)
  | _ => None
  }

@val @scope("Object") @val @scope("Object")
external entries: dict<'entry> => array<(string, 'entry)> = "entries"
@val @scope("Object")
external fromEntries: array<(string, 'entry)> => dict<'entry> = "fromEntries"
@val @scope("Object")
external copy: (dict<'a>, dict<'a>) => dict<'a> = "assign"

let dropping = (previous, matches) => {
  let cells = entries(previous)
  let retained = cells->Array.filter(((key, _)) => !matches(key))
  if cells->Array.length == retained->Array.length {
    previous
  } else {
    retained->fromEntries->freeze
  }
}
