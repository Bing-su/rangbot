type definition = {groupId: string, startOn: array<string>, endOn: array<string>}

type boundary = Open(string) | Close(string)

type t = {
  groups: Set.t<string>,
  transitions: Map.t<string, array<boundary>>,
  active: Map.t<string, Set.t<string>>,
}

let create = definitions => {
  let transitions = Map.make()
  let groups = Set.make()
  let add = (trigger, change) =>
    switch transitions->Map.get(trigger) {
    | None => transitions->Map.set(trigger, [change])
    | Some(changes) => changes->Array.push(change)
    }
  definitions->Array.forEach(({groupId, startOn, endOn}) => {
    groups->Set.add(groupId)
    startOn->Array.forEach(id => add(id, Open(groupId)))
    endOn->Array.forEach(id => add(id, Close(groupId)))
  })
  {groups, transitions, active: Map.make()}
}

let clear = rounds => rounds.active->Map.size == 0 ? rounds : {...rounds, active: Map.make()}

type admission = Ungrouped | Closed | Active

let admit = (rounds, group) =>
  switch group {
  | Some(id) if rounds.active->Map.has(id) => Active
  | Some(id) if rounds.groups->Set.has(id) => Closed
  | _ => Ungrouped
  }

let copyActive = rounds => rounds.active->Map.entries->Map.fromIterator

type reservation = Unavailable | AlreadyScheduled | Reserved({rounds: t})

// The session installs the new ledger only if the task commits successfully.
let reserve = (rounds, group, key) =>
  switch rounds.active->Map.get(group) {
  | None => Unavailable
  | Some(keys) if keys->Set.has(key) => AlreadyScheduled
  | Some(keys) =>
    let scheduled = keys->Set.values->Set.fromIterator
    scheduled->Set.add(key)
    let active = copyActive(rounds)
    active->Map.set(group, scheduled)
    Reserved({rounds: {...rounds, active}})
  }

type transition = {rounds: t, discarded: array<string>}

// Reopening discards the previous round just like closing it. The schema
// guarantees a trigger occurs at most once per group.
let accept = (rounds, trigger) =>
  switch rounds.transitions->Map.get(trigger) {
  | None => None
  | Some(changes) =>
    let active = copyActive(rounds)
    let discarded = changes->Array.map(change =>
      switch change {
      | Open(group) =>
        active->Map.set(group, Set.make())
        group
      | Close(group) =>
        active->Map.delete(group)->ignore
        group
      }
    )
    Some({rounds: {...rounds, active}, discarded})
  }
