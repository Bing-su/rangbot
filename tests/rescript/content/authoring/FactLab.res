module Local = LocalMechanic
type writer = string => Local.listener
type registry = {slots: Map.t<writer, string>, listeners: array<Local.listener>}
type query<'a> = registry => Local.memory => 'a

// The writer's identity belongs to the declaration. Slot numbers belong to one compilation.
let fact = (observation, storage): query<_> => {
  let writer = slot => {
    let (_, write) = storage(slot)
    Local.listen(observation, ~write, ())
  }
  registry => {
    let slot = switch registry.slots->Map.get(writer) {
    | Some(slot) => slot
    | None =>
      let slot = Int.toString(registry.slots->Map.size)
      registry.slots->Map.set(writer, slot)
      registry.listeners->Array.push(writer(slot))
      slot
    }
    let (read, _) = storage(slot)
    read
  }
}

let byTarget = observation =>
  fact(observation, slot => {
    let (read, write) = Local.column(slot)
    (memory => id => read(memory, id), write)
  })
let partners = observation =>
  fact(observation, slot => {
    let (read, write) = Local.partners(slot)
    (memory => id => read(memory, id), write)
  })
let consistent = observation => fact(observation, Local.consistentByTarget)

let triple = observation => fact(observation, Local.triple)

let remember = (registry, query: query<_>) => query(registry)
let mechanic = (id, ~round=?, build) => {
  let registry = {slots: Map.make(), listeners: []}
  let decisions = build(registry)
  Local.mechanic(id, ~round?, registry.listeners->Array.concat(decisions))
}
