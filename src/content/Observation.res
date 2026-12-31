open EncounterDefinition

type memory = dict<string>
type context<'state, 'event> = {
  state: 'state,
  event: 'event,
  world: WorldState.queries,
  localState: memory,
}
type result = {localState: memory, alerts?: array<authoredAlert>, diagnostic?: diagnostic}
type handler
type binding<'state, 'event, 'match> = {
  match: 'match,
  preRun: context<'state, 'event> => memory,
  delayMs?: float,
  task?: pendingTask<context<'state, 'event>>,
  postRun?: context<'state, 'event> => result,
}
external pack: binding<'state, 'event, 'match> => handler = "%identity"
type group<'state> = {
  id: string,
  condition: context<'state, unknown> => bool,
  events: dict<array<handler>>,
}
external bind: group<'state> => trigger = "%identity"

type lifetime<'state> =
  | Consume
  | OncePerPhase({phase: 'state => option<string>, cancelOn: taskCancellation})
type schedule = {
  delayMs: float,
  cancelOn: option<taskCancellation>,
  resolve: (memory, WorldState.queries) => result,
}
type collector = {
  kind: string,
  install: 'state. (string, lifetime<'state>, option<schedule>) => handler,
}
type registry = Map.t<collector, string>
type t<'value> = {
  clock: collector,
  prepare: registry => (memory, WorldState.queries) => option<'value>,
}

let collector = (kind, match, write) => {
  let install = (prefix, lifetime, schedule) => {
    let preRun = (ctx: context<_, _>) => {
      let draft = switch lifetime {
      | Consume => Dict.copy(ctx.localState)
      | OncePerPhase({phase}) =>
        let key = phase(ctx.state)->Option.getOrThrow
        Dict.get(ctx.localState, "phase") == Some(key)
          ? Dict.copy(ctx.localState)
          : dict{"phase": key}
      }
      write(prefix, draft, ctx.event, ctx.world)
      draft
    }
    switch schedule {
    | None => pack({match, preRun})
    | Some({delayMs, cancelOn, resolve}) =>
      pack({
        match,
        preRun,
        delayMs,
        task: {policy: KeepPending, ?cancelOn},
        postRun: ({world, localState}) => resolve(localState, world),
      })
    }
  }
  {kind, install}
}

let register = (registry, clock) =>
  switch registry->Map.get(clock) {
  | Some(prefix) => prefix
  | None =>
    let prefix = Int.toString(registry->Map.size) ++ "/"
    registry->Map.set(clock, prefix)
    prefix
  }

let source = (kind, match, write, read) => {
  let clock = collector(kind, match, write)
  {
    clock,
    prepare: registry => {
      let prefix = register(registry, clock)
      (memory, world) => read(prefix, memory, world)
    },
  }
}

// The left observation starts the timer. Both readers see the latest committed facts.
let withLatest = (first, other) => {
  clock: first.clock,
  prepare: registry => {
    let readFirst = first.prepare(registry)
    let readOther = other.prepare(registry)
    (memory, world) =>
      switch (readFirst(memory, world), readOther(memory, world)) {
      | (Some(a), Some(b)) => Some((a, b))
      | _ => None
      }
  },
}

let afterFirst = (~id, ~delayMs, ~lifetime, observation, decide) => {
  let registry = Map.make()
  let read = observation.prepare(registry)
  let condition = ({state, localState}: context<_, _>) =>
    switch lifetime {
    | Consume => true
    | OncePerPhase({phase}) =>
      switch phase(state) {
      | None => false
      | Some(key) => Dict.get(localState, "phase") != Some(key) || !Dict.has(localState, "called")
      }
    }
  let resolve = (memory, world) => {
    let guidance = read(memory, world)->Option.mapOr(RaidTrigger.MissingEvidence, decide)
    let localState = switch (lifetime, guidance) {
    | (Consume, _) => dict{}
    | (OncePerPhase(_), MissingEvidence) => memory
    | (OncePerPhase(_), Show(_)) =>
      let next = Dict.copy(memory)
      next->Dict.set("called", "yes")
      next
    }
    switch guidance {
    | Show(alerts) => {localState, alerts}
    | MissingEvidence => {localState, diagnostic: InsufficientEvidence}
    }
  }
  let cancelOn = switch lifetime {
  | Consume => None
  | OncePerPhase({cancelOn}) => Some(cancelOn)
  }
  let events = dict{}
  registry->Map.forEachWithKey((prefix, collector) => {
    let schedule = collector === observation.clock ? Some({delayMs, cancelOn, resolve}) : None
    let handlers = events->Dict.get(collector.kind)->Option.getOr([])
    events->Dict.set(
      collector.kind,
      handlers->Array.concat([collector.install(prefix, lifetime, schedule)]),
    )
  })
  bind({id, condition, events})
}

type subject = registry => (memory, WorldState.queries) => option<string>
let player: subject = _ => (_, world) => world.player.id

// Selecting an actor adds its dependencies without changing which event starts the timer.
let select = (clock, read, subject: subject) => {
  clock,
  prepare: registry => {
    let prefix = register(registry, clock)
    let actorId = subject(registry)
    (memory, world) => actorId(memory, world)->Option.flatMap(id => read(prefix, memory, world, id))
  },
}

type effect = {targetId: string, effectId: string}
let byTarget = entries => {
  let effects = matchEffects(entries)
  let match: effectMatch = {effectId: Many(effects.keys)}
  let write = (prefix, memory, event: effect, world: WorldState.queries) =>
    world.actor(Some(event.targetId)).id->Option.forEach(id =>
      memory->Dict.set(prefix ++ id, event.effectId)
    )
  let read = (prefix, memory, _, id) => memory->Dict.get(prefix ++ id)->Option.map(effects.require)
  let clock = collector("GainsEffect", match, write)
  subject => select(clock, read, subject)
}

type tether = {id: string, sourceId: string, targetId: string, source: string, target: string}
type partnership<'value> = {
  actor: WorldState.actor,
  name: string,
  link: 'value,
  others: array<(string, 'value)>,
}
let column = (memory, prefix) =>
  memory
  ->Dict.toArray
  ->Array.filterMap(((key, value)) =>
    key->String.startsWith(prefix)
      ? Some((key->String.slice(~start=prefix->String.length), value))
      : None
  )

let actorOf = (partnership: t<partnership<_>>): subject =>
  registry => {
    let read = partnership.prepare(registry)
    (memory, world) => read(memory, world)->Option.flatMap(pair => pair.actor.id)
  }

let partnerOf = (subject, entries) => {
  let links = matchTethers(entries)
  let match: tetherMatch = {id: Many(links.keys)}
  let write = (prefix, memory, event: tether, world: WorldState.queries) => {
    let record = (id, name, buddy, buddyName) => {
      memory->Dict.set(prefix ++ "buddy/" ++ id, buddy)
      memory->Dict.set(prefix ++ "buddyName/" ++ id, buddyName)
      memory->Dict.set(prefix ++ "name/" ++ id, name)
      memory->Dict.set(prefix ++ "link/" ++ id, event.id)
    }
    switch (world.actor(Some(event.sourceId)).id, world.actor(Some(event.targetId)).id) {
    | (Some(a), Some(b)) =>
      record(a, event.source, b, event.target)
      record(b, event.target, a, event.source)
    | _ => ()
    }
  }
  let read = (prefix, memory, world: WorldState.queries, me) =>
    Dict.get(memory, prefix ++ "buddy/" ++ me)->Option.map(buddy => {
      let link = id => links.require(memory->Dict.get(prefix ++ "link/" ++ id)->Option.getOrThrow)
      let others =
        column(memory, prefix ++ "name/")->Array.filterMap(((id, name)) =>
          id == me || id == buddy ? None : Some((name, link(id)))
        )
      {
        actor: world.actor(Some(buddy)),
        name: memory->Dict.get(prefix ++ "buddyName/" ++ me)->Option.getOrThrow,
        link: link(me),
        others,
      }
    })
  select(collector("Tether", match, write), read, subject)
}

type targetedPlayers = {me: string, targets: array<string>}
let castTargets = (boss: enemy, abilityId) => {
  let match: castMatch = {source: boss.name, abilityId: One(abilityId)}
  let write = (prefix, memory, event: targetEvent, _) =>
    EncounterActors.playerId(Some(event.targetId))->Option.forEach(id =>
      memory->Dict.set(prefix ++ id, id)
    )
  let read = (prefix, memory, world: WorldState.queries) =>
    world.player.id->Option.map(me => {
      me,
      targets: column(memory, prefix)->Array.map(((_, id)) => id),
    })
  source("StartsUsing", match, write, read)
}

type cast = {abilityId: string}
let castSource = (boss: enemy, entries, write, read) => {
  let table = matchAbility(entries)
  let match: castMatch = {source: boss.name, abilityId: Many(table.keys)}
  source(
    "StartsUsing",
    match,
    (prefix, memory, event: cast, _) => write(prefix, memory, event.abilityId),
    (prefix, memory, _) => read(prefix, memory, table.require),
  )
}

let latestCast = (boss, entries) =>
  castSource(
    boss,
    entries,
    (key, memory, id) => memory->Dict.set(key, id),
    (key, memory, decode) => memory->Dict.get(key)->Option.map(decode),
  )

let sequence = (boss, entries, ~limit) => {
  if limit < 1 {
    JsError.throwWithMessage("An observed sequence needs a positive limit")
  }
  let key = (prefix, index) => prefix ++ Int.toString(index)
  let append = (prefix, memory, id) => {
    // A single extra entry distinguishes overflow from an exactly full sequence.
    let count = column(memory, prefix)->Array.length
    if count <= limit {
      memory->Dict.set(key(prefix, count), id)
    }
  }
  let read = (prefix, memory, decode) => {
    let count = column(memory, prefix)->Array.length
    if count == 0 || count > limit {
      None
    } else {
      Some(
        Array.fromInitializer(~length=count, index =>
          decode(memory->Dict.get(key(prefix, index))->Option.getOrThrow)
        ),
      )
    }
  }
  castSource(boss, entries, append, read)
}
type guidance = RaidTrigger.guidance<array<EncounterDefinition.authoredAlert>>
type decision<'value> = 'value => guidance
type rec rule<'value> = {
  withLatest: 'other. t<'other> => rule<('value, 'other)>,
  consume: (string, ~afterFirstMs: float=?, decision<'value>) => EncounterDefinition.trigger,
  oncePerPhase: 'state. (
    string,
    ~phase: 'state => option<string>,
    ~cancelOn: EncounterDefinition.taskCancellation,
    ~afterFirstMs: float=?,
    decision<'value>,
  ) => EncounterDefinition.trigger,
}

let rec on: 'value. t<'value> => rule<'value> = observation => {
  withLatest: other => on(withLatest(observation, other)),
  consume: (id, ~afterFirstMs=0.0, decide) =>
    afterFirst(~id, ~delayMs=afterFirstMs, ~lifetime=Consume, observation, decide),
  oncePerPhase: (id, ~phase, ~cancelOn, ~afterFirstMs=0.0, decide) =>
    afterFirst(
      ~id,
      ~delayMs=afterFirstMs,
      ~lifetime=OncePerPhase({phase, cancelOn}),
      observation,
      decide,
    ),
}

let show = (key, ~options=?): guidance => Show([authoredAlert(key, ~options?)])
