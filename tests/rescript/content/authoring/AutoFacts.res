module Facts = FactLab

let at = (query: Facts.query<_>, id): Facts.query<_> =>
  registry => {
    let lookup = query(registry)
    memory => lookup(memory)(id)
  }

let both = (left: Facts.query<_>, right: Facts.query<_>): Facts.query<_> =>
  registry => {
    let a = left(registry)
    let b = right(registry)
    memory => (a(memory), b(memory))
  }

// Resolve the dependency list once, before the first event, even for conditional reads.
let on = (observation, ~using: Facts.query<_>, ~afterFirstMs=?, decide) =>
  registry => {
    let read = using(registry)
    LocalMechanic.listen(
      observation,
      ~afterFirstMs?,
      ~resolve=(memory, value) => decide(read(memory), value),
      (),
    )
  }
let mechanic = (id, ~round=?, decisions) =>
  Facts.mechanic(id, ~round?, registry => decisions->Array.map(build => build(registry)))
