// Open one collection on ActionExecution. Later ActionEffect rows can only
// contribute to that execution, even when two rounds overlap.
type fields = {...ActionExecutions.fields, targetId: string, targetIndex: int, targetCount: int}
type row = {key: string, index: int, count: int, id: option<string>}
type victim = {index: int, id: string}
type t = {key: string, expected: int, victims: array<victim>, conflicting: bool}

let start = event => {
  key: ActionExecutions.actionExecutionKey(event),
  expected: 0,
  victims: [],
  conflicting: false,
}

let read = (event: fields): row => {
  key: ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields)),
  index: event.targetIndex,
  count: event.targetCount,
  id: ActorIdentity.normalizeActorId(event.targetId),
}

let observe = (targets: t, {key, index, count, id}: row) => {
  if targets.key != key {
    targets
  } else {
    let expected = targets.expected == 0 ? count : targets.expected
    let conflicting = targets.conflicting || count != expected || index < 0 || index >= count
    switch id {
    | None => {...targets, expected, conflicting}
    | Some(id) =>
      let duplicate =
        targets.victims->Array.some(victim => victim.index == index && victim.id == id)
      if duplicate {
        {...targets, expected, conflicting}
      } else {
        let occupied = targets.victims->Array.some(victim => victim.index == index)
        {
          ...targets,
          expected,
          conflicting: conflicting || occupied,
          victims: [...targets.victims, {index, id}],
        }
      }
    }
  }
}

// A direct hit is useful even when the rows cannot prove someone was missed.
let includes = (targets, id) => targets.victims->Array.some(victim => victim.id == id)
let complete = targets =>
  !targets.conflicting && targets.expected > 0 && targets.victims->Array.length == targets.expected

// Several executions may contribute to one assignment. Only registered
// executions accept targets, so a delayed row cannot reopen a closed group.
type group = array<t>

let register = (group: group, event) => [...group, start(event)]

let collect = (group: group, event) => {
  let row = read(event)
  group->Array.map(targets => observe(targets, row))
}

let hasHit = (group: group, id) => group->Array.some(targets => includes(targets, id))

let completePlayers = (group: group) => {
  if group->Array.length == 0 || !(group->Array.every(complete)) {
    None
  } else {
    let ids = group->Array.flatMap(targets => targets.victims->Array.map(victim => victim.id))
    if ids->Array.every(id => EncounterActors.playerId(Some(id))->Option.isSome) {
      Some(ids->Set.fromArray)
    } else {
      None
    }
  }
}
