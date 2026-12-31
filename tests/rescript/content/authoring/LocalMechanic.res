open EncounterDefinition

// Each group owns a flat set of facts. Only the engine retains them between events.
type memory = dict<string>
type context<'event> = {event: 'event, localState: memory}
type output = {
  localState?: memory,
  alerts?: array<authoredAlert>,
  diagnostic?: diagnostic,
  retract?: array<string>,
}
type binding<'event, 'filter> = {
  match: 'filter,
  preRun?: context<'event> => memory,
  delayMs?: float,
  task?: pendingTask<context<'event>>,
  postRun?: context<'event> => output,
}
type handler
external handler: binding<'event, 'filter> => handler = "%identity"
type round = {startOn: string, endOn: string}
type group = {id: string, events: dict<array<handler>>, round?: round}
external bindGroup: group => trigger = "%identity"
type listener = {kind: string, binding: string => handler}

let mechanic = (id, ~round=?, listeners) => {
  let events = dict{}
  // KeepPending is scoped to the group and key. Only repetitions of this listener compete.
  listeners->Array.forEachWithIndex(({kind, binding}, index) => {
    let handlers = events->Dict.get(kind)->Option.getOr([])
    events->Dict.set(kind, handlers->Array.concat([binding(Int.toString(index))]))
  })
  bindGroup({id, events, ?round})
}

@val external kindName: 'kind => string = "String"
let listen = (
  observation: ObservationLab.observation<_, _, _, _>,
  ~write=?,
  ~afterFirstMs=?,
  ~resolve=?,
  (),
) => {
  let preRun = write->Option.map(update =>
    ({localState, event}: context<_>) => {
      let draft = Dict.copy(localState)
      update(draft, observation.read(event))
      draft
    }
  )
  let postRun = resolve->Option.map(decide =>
    ({localState, event}: context<_>) => {
      let result: decision<memory> = decide(localState, observation.read(event))
      {
        localState: ?result.state,
        alerts: ?result.alerts,
        diagnostic: ?result.diagnostic,
        retract: ?result.retract,
      }
    }
  )
  {
    kind: kindName(observation.eventKind),
    binding: key =>
      handler({
        match: observation.match,
        ?preRun,
        delayMs: ?afterFirstMs,
        task: ?(afterFirstMs->Option.map(_ => {policy: KeepPending, key: _ => key})),
        ?postRun,
      }),
  }
}

let column = name => {
  let key = id => name ++ "/" ++ id
  let read = (memory, id) => memory->Dict.get(key(id))
  let write = (draft, (id, value)) => draft->Dict.set(key(id), value)
  (read, write)
}

type triple = {steps: option<(string, string, string)>, cleared: memory}
let triple = slot => {
  let a = slot ++ "/first"
  let b = slot ++ "/second"
  let c = slot ++ "/third"
  let overflow = slot ++ "/overflow"
  let write = (draft, step) => {
    let next = [a, b, c]->Array.find(key => !Dict.has(draft, key))
    draft->Dict.set(next->Option.getOr(overflow), step)
  }
  let read = memory => {
    let steps = switch (
      Dict.get(memory, a),
      Dict.get(memory, b),
      Dict.get(memory, c),
      Dict.get(memory, overflow),
    ) {
    | (Some(x), Some(y), Some(z), None) => Some((x, y, z))
    | _ => None
    }
    let cleared = Dict.copy(memory)
    [a, b, c, overflow]->Array.forEach(key => cleared->Dict.delete(key))
    {steps, cleared}
  }
  (read, write)
}

let consumeTriple = (id, steps, finishers, announce) => {
  let (read, append) = triple("steps")
  let finish = (memory, value) => {
    let {steps, cleared} = read(memory)
    switch steps {
    | Some(values) => announce(cleared, value, values)
    | None => {state: cleared, diagnostic: InsufficientEvidence}
    }
  }
  mechanic(id, [listen(steps, ~write=append, ()), listen(finishers, ~resolve=finish, ())])
}

let partners = name => {
  let (partner, setPartner) = column(name ++ "/partner")
  let (range, setRange) = column(name ++ "/range")
  let connect = (draft, (a, b, distance)) => {
    let assign = (id, other) => {
      setPartner(draft, (id, other))
      setRange(draft, (id, distance))
    }
    assign(a, b)
    assign(b, a)
  }
  let read = (memory, id) =>
    switch (partner(memory, id), range(memory, id)) {
    | (Some(other), Some(distance)) => Some((other, distance))
    | _ => None
    }
  (read, connect)
}

let consistentByTarget = name => {
  let (previous, remember) = column(name ++ "/value")
  let conflict = name ++ "/conflict"
  let record = (draft, (id, value)) => {
    if previous(draft, id)->Option.mapOr(false, old => old != value) {
      draft->Dict.set(conflict, "yes")
    }
    remember(draft, (id, value))
  }
  (memory => !Dict.has(memory, conflict), record)
}
