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
  condition?: context<'state, 'event> => bool,
  preRun?: context<'state, 'event> => memory,
  delayMs?: float,
  task?: pendingTask<context<'state, 'event>>,
  postRun?: context<'state, 'event> => result,
}
external pack: binding<'state, 'event, 'match> => handler = "%identity"
type passive<'state, 'event, 'match> = {
  match: 'match,
  condition?: context<'state, 'event> => bool,
  collect: context<'state, 'event> => memory,
}
external packPassive: passive<'state, 'event, 'match> => handler = "%identity"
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
type collectorRole = CollectOnly | FollowGroup | StartWindow(schedule)
type collector = {
  kind: string,
  install: 'state. (string, option<'state => option<string>>, collectorRole) => handler,
}
type usage = Lead | Sample
type registration = {prefix: string, usage: usage}
type registry = Map.t<collector, registration>
type t<'value> = (registry, usage) => (memory, WorldState.queries) => option<'value>

let collector = (~accept=?, kind, match, write) => {
  let install = (prefix, phase, role) => {
    let condition =
      accept->Option.map(test => ({event, world}: context<_, _>) => test(event, world))
    let preRun = (ctx: context<_, _>) => {
      let draft = switch phase {
      | None => Dict.copy(ctx.localState)
      | Some(phase) =>
        let key = phase(ctx.state)->Option.getOrThrow
        Dict.get(ctx.localState, "phase") == Some(key)
          ? Dict.copy(ctx.localState)
          : dict{"phase": key}
      }
      write(prefix, draft, ctx.event, ctx.world)
      draft
    }
    switch role {
    | CollectOnly => packPassive({match, ?condition, collect: preRun})
    | FollowGroup => pack({match, ?condition, preRun})
    | StartWindow({delayMs, cancelOn, resolve}) =>
      pack({
        match,
        ?condition,
        preRun,
        delayMs,
        task: {policy: KeepPending, ?cancelOn},
        postRun: ({world, localState}) => resolve(localState, world),
      })
    }
  }
  {kind, install}
}

let register = (registry: registry, source, usage) =>
  switch registry->Map.get(source) {
  // The leading input registers before its dependencies. A later read may reuse it.
  | Some(entry) => entry.prefix
  | None =>
    let prefix = Int.toString(registry->Map.size) ++ "/"
    registry->Map.set(source, {prefix, usage})
    prefix
  }

let source = (~accept=?, kind, match, write, read) => {
  let input = collector(~accept?, kind, match, write)
  (registry, usage) => {
    let prefix = register(registry, input, usage)
    (memory, world) => read(prefix, memory, world)
  }
}

let pair = (first, other): t<_> =>
  (registry, usage) => {
    let readFirst = first(registry, usage)
    let readOther = other(registry, Sample)
    (memory, world) =>
      switch (readFirst(memory, world), readOther(memory, world)) {
      | (Some(a), Some(b)) => Some((a, b))
      | _ => None
      }
  }

type guidance = RaidTrigger.guidance<array<authoredAlert>>
type decision<'value> = 'value => guidance

let outcome = (guidance: guidance, ~state=?): EncounterDefinition.decision<_> =>
  switch guidance {
  | MissingEvidence => {?state, diagnostic: InsufficientEvidence}
  | Silent => {state: ?state}
  | Show(alerts) => {?state, alerts}
  }

// A completed silent decision spends the same evidence as an announcement.
let resolve = (input, decide: decision<_>, ~onSuccess, ~onMissing): result => {
  let guidance = input->Option.mapOr(RaidTrigger.MissingEvidence, decide)
  let localState = switch guidance {
  | MissingEvidence => onMissing
  | Silent | Show(_) => onSuccess()
  }
  let {?alerts, ?diagnostic} = outcome(guidance)
  {localState, ?alerts, ?diagnostic}
}

let appendHandler = (events, kind, handler) => {
  let handlers = events->Dict.get(kind)->Option.getOr([])
  events->Dict.set(kind, handlers->Array.concat([handler]))
}

let collectEvents = (registry: registry, phase, roleOf) => {
  let events = dict{}
  registry->Map.forEachWithKey(({prefix, usage}, collector) =>
    appendHandler(events, collector.kind, collector.install(prefix, phase, roleOf(usage)))
  )
  events
}

// Install evidence first so a cast that also supplies its own input sees the new value.
let react = (id, registry, role, kind, handler) => {
  let events = collectEvents(registry, None, _ => role)
  appendHandler(events, kind, handler)
  bind({id, condition: _ => true, events})
}

let compile = (delayMs, prepare, id, lifetime, decide) => {
  let registry = Map.make()
  let read = prepare(registry, Lead)
  let condition = ({state, localState}: context<_, _>) =>
    switch lifetime {
    | Consume => true
    | OncePerPhase({phase}) =>
      switch phase(state) {
      | None => false
      | Some(key) => Dict.get(localState, "phase") != Some(key) || !Dict.has(localState, "called")
      }
    }
  let deliver = (memory, world) => {
    let input = read(memory, world)
    switch lifetime {
    | Consume => resolve(input, decide, ~onSuccess=() => dict{}, ~onMissing=dict{})
    | OncePerPhase(_) =>
      resolve(input, decide, ~onMissing=memory, ~onSuccess=() => {
        let next = Dict.copy(memory)
        next->Dict.set("called", "yes")
        next
      })
    }
  }
  let (phase, cancelOn) = switch lifetime {
  | Consume => (None, None)
  | OncePerPhase({phase, cancelOn}) => (Some(phase), Some(cancelOn))
  }
  let events = collectEvents(registry, phase, usage =>
    usage == Lead ? StartWindow({delayMs, cancelOn, resolve: deliver}) : FollowGroup
  )
  bind({id, condition, events})
}

type subject = registry => (memory, WorldState.queries) => option<string>
let player: subject = _ => (_, world) => world.player.id

// Selecting an actor adds its dependencies without changing which event starts the timer.
let select = (input, read, subject: subject) =>
  (registry, usage) => {
    let prefix = register(registry, input, usage)
    let actorId = subject(registry)
    (memory, world) => actorId(memory, world)->Option.flatMap(id => read(prefix, memory, world, id))
  }

type effect = {targetId: string, effectId: string}
let optional = observation =>
  (registry, usage) => {
    let read = observation(registry, usage)
    (memory, world) => Some(read(memory, world))
  }

let observeEffect = (~accept=?, eventKind: effectEvent, entries, matchEffectsOn) => {
  let effects = matchEffects(entries)
  let match: effectMatch = matchEffectsOn(Many(effects.keys))
  let kind = switch eventKind {
  | GainsEffect => "GainsEffect"
  | LosesEffect => "LosesEffect"
  }
  source(
    ~accept?,
    kind,
    match,
    (key, memory, event: effect, _) => memory->Dict.set(key, event.effectId),
    (key, memory, _) => memory->Dict.get(key)->Option.map(effects.require),
  )
}

let personalEffect = (~fromBoss: option<enemy>=?, entries) =>
  observeEffect(
    ~accept=(event: effect, world: WorldState.queries) =>
      world.player.matches(Some(event.targetId)),
    GainsEffect,
    entries,
    effectId =>
      switch fromBoss {
      | None => {effectId: effectId}
      | Some(boss) => {effectId, source: boss.name}
      },
  )

let effectOn = (boss: enemy, kind, entries) =>
  observeEffect(kind, entries, effectId => {effectId, target: boss.name})

let byTarget = entries => {
  let effects = matchEffects(entries)
  let match: effectMatch = {effectId: Many(effects.keys)}
  let write = (prefix, memory, event: effect, world: WorldState.queries) =>
    world.actor(Some(event.targetId)).id->Option.forEach(id =>
      memory->Dict.set(prefix ++ id, event.effectId)
    )
  let read = (prefix, memory, _, id) => memory->Dict.get(prefix ++ id)->Option.map(effects.require)
  let input = collector("GainsEffect", match, write)
  subject => select(input, read, subject)
}

type tether = {id: string, sourceId: string, targetId: string, source: string, target: string}
type partnership<'value> = {
  id: string,
  role: Null.t<string>,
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
    let read = partnership(registry, Sample)
    (memory, world) => read(memory, world)->Option.map(pair => pair.id)
  }

let partnerOf = (subject, entries) => {
  let links = matchTethers(entries)
  let match: tetherMatch = {id: Many(links.keys)}
  let write = (prefix, memory, event: tether, world: WorldState.queries) => {
    let detach = id =>
      Dict.get(memory, prefix ++ "buddy/" ++ id)->Option.forEach(previous => {
        memory->Dict.delete(prefix ++ "buddy/" ++ previous)
        memory->Dict.delete(prefix ++ "name/" ++ previous)
        memory->Dict.delete(prefix ++ "link/" ++ previous)
      })
    let record = (id, name, buddy) => {
      memory->Dict.set(prefix ++ "buddy/" ++ id, buddy)
      memory->Dict.set(prefix ++ "name/" ++ id, name)
      memory->Dict.set(prefix ++ "link/" ++ id, event.id)
    }
    switch (world.actor(Some(event.sourceId)).id, world.actor(Some(event.targetId)).id) {
    | (Some(a), Some(b)) if a != b =>
      detach(a)
      detach(b)
      record(a, event.source, b)
      record(b, event.target, a)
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
        id: buddy,
        role: world.actor(Some(buddy)).role(None)->Null.fromOption,
        name: memory->Dict.get(prefix ++ "name/" ++ buddy)->Option.getOrThrow,
        link: link(me),
        others,
      }
    })
  select(collector("Tether", match, write), read, subject)
}

type targetedPlayers = {me: string, targets: array<string>}
let addTarget = (prefix, memory, event: targetEvent) =>
  EncounterActors.playerId(Some(event.targetId))->Option.forEach(id =>
    memory->Dict.set(prefix ++ id, id)
  )

let castTargets = (boss: enemy, abilityId) => {
  let match: castMatch = {source: boss.name, abilityId: One(abilityId)}
  let write = (prefix, memory, event, _) => addTarget(prefix, memory, event)
  let read = (prefix, memory, world: WorldState.queries) =>
    world.player.id->Option.map(me => {
      me,
      targets: column(memory, prefix)->Array.map(((_, id)) => id),
    })
  source("StartsUsing", match, write, read)
}

let observeCasts = (casts: castSource<_>, write, read) =>
  source(
    "StartsUsing",
    casts.match,
    (prefix, memory, event: castId, _) => write(prefix, memory, event.abilityId),
    (prefix, memory, _) => read(prefix, memory, casts.decode),
  )

let readLatest = (key, memory, decode) => memory->Dict.get(key)->Option.map(decode)

let latest = casts =>
  observeCasts(casts, (key, memory, id) => memory->Dict.set(key, id), readLatest)

type markerEvent = {markerId: string}
let latestMarker = entries => {
  let markers = matchMarkers(entries)
  let match: markerMatch = {markerId: Many(markers.keys)}
  source(
    "headMarker",
    match,
    (key, memory, event: markerEvent, _) => memory->Dict.set(key, event.markerId),
    (key, memory, _) => readLatest(key, memory, markers.require),
  )
}

type input<'state, 'value> = State('state => 'value) | Observed(t<'value>)
type receipt<'state> = {state: 'state, nowMs: float}

let prepareInput = (registry, input) =>
  switch input {
  | State(select) => (state, _, _) => Some(select(state))
  | Observed(observation) =>
    let read = observation(registry, Sample)
    (_, memory, world) => read(memory, world)
  }

type cast<'attack> = {attack: 'attack, position: option<CompassGeometry.point>}
type castEvent = {...castId, x?: CompassGeometry.logCoordinate, y?: CompassGeometry.logCoordinate}
type snapshot<'a> = {value?: 'a}
type delivery<'state, 'a> = {...context<'state, castEvent>, capture: snapshot<'a>}
type delayedReader<'state, 'a> = {
  match: castMatch,
  condition?: receipt<'state> => bool,
  suppressMs?: float,
  delayMs: interval<ReactionTiming.castContext>,
  updateState?: receipt<'state> => 'state,
  capture: context<'state, castId> => snapshot<'a>,
  guard?: delivery<'state, 'a> => bool,
  postRun: delivery<'state, 'a> => EncounterDefinition.decision<'state>,
}
external packDelayed: delayedReader<'state, 'a> => handler = "%identity"

let at = (
  attacks: castSource<_>,
  timing,
  id,
  ~condition=?,
  ~suppressGroupMs=?,
  ~updateState=?,
  ~capture,
  ~guard=?,
  ~read,
  decide,
) => {
  let registry = Map.make()
  let atStart = prepareInput(registry, capture)
  let atDeadline = prepareInput(registry, read)
  let postRun = (
    {event, capture, state, localState, world}: delivery<_, _>,
  ): EncounterDefinition.decision<_> =>
    switch (capture.value, atDeadline(state, localState, world)) {
    | (Some(locked), Some(current)) =>
      let cast = {
        attack: attacks.decode(event.abilityId),
        position: switch (event.x, event.y) {
        | (Some(x), Some(y)) => CombatContext.point(x, y)
        | _ => None
        },
      }
      decide(cast, locked, current)
    | _ => {diagnostic: InsufficientEvidence}
    }
  react(
    id,
    registry,
    FollowGroup,
    "StartsUsing",
    packDelayed({
      match: attacks.match,
      condition: ?(condition->Option.map(test => ({state}: receipt<_>) => test(state))),
      suppressMs: ?suppressGroupMs,
      delayMs: castDelay(timing),
      ?updateState,
      capture: ({state, localState, world}) =>
        switch atStart(state, localState, world) {
        // Omit missing evidence because undefined is not a JSON capture value.
        | None => {}
        | Some(value) => {value: value}
        },
      guard: ?(
        guard->Option.map(check =>
          ({state, capture}: delivery<_, _>) =>
            capture.value->Option.mapOr(true, locked => check(locked, state))
        )
      ),
      postRun,
    }),
  )
}

type access = Once | Repeat
type readerRule<'match> = {
  match: 'match,
  task?: pendingTask<context<unknown, castId>>,
  suppressMs?: float,
  delayMs: interval<ReactionTiming.castContext>,
  postRun: context<unknown, castId> => result,
}
external packReader: readerRule<'match> => handler = "%identity"

type assignmentTrigger = OnCast(castTime) | OnImpact

let onEach = (
  id,
  casts: castSource<_>,
  ~latest as assignments: castSource<_>,
  ~access,
  ~trigger=OnCast(CastStart),
  ~suppressMs=?,
  ~cancelOn=?,
  decide,
) => {
  let registry = Map.make()
  let read = latest(assignments)(registry, Sample)
  let postRun = ({event, localState, world}: context<_, castId>) => {
    let value = read(localState, world)
    let onSuccess = () =>
      switch access {
      | Once => dict{}
      | Repeat => localState
      }
    resolve(Some((casts.decode(event.abilityId), value)), decide, ~onSuccess, ~onMissing=localState)
  }
  let add = (kind, match, delayMs) =>
    react(
      id,
      registry,
      CollectOnly,
      kind,
      packReader({
        match,
        ?suppressMs,
        task: ?(cancelOn->Option.map(cancelOn => {cancelOn: cancelOn})),
        delayMs,
        postRun,
      }),
    )
  switch trigger {
  | OnCast(timing) => add("StartsUsing", casts.match, castDelay(timing))
  | OnImpact => add("ActionExecution", casts.sameIdExecution, Fixed(0.0))
  }
}

let sequence = (casts, ~limit) => {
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
  observeCasts(casts, append, read)
}
type rule<'value> = {
  consume: (string, decision<'value>) => EncounterDefinition.trigger,
  oncePerPhase: 'state. (
    string,
    ~phase: 'state => option<string>,
    ~cancelOn: EncounterDefinition.taskCancellation,
    decision<'value>,
  ) => EncounterDefinition.trigger,
}

let on = (observation: t<_>, ~afterFirstMs=0.0) => {
  consume: (id, decide) => compile(afterFirstMs, observation, id, Consume, decide),
  oncePerPhase: (id, ~phase, ~cancelOn, decide) =>
    compile(afterFirstMs, observation, id, OncePerPhase({phase, cancelOn}), decide),
}

let onEffectLoss = (boss: enemy, effectId, ~read: t<_>) => {
  let match: effectMatch = {effectId: One(effectId), target: boss.name}
  let loss = collector("LosesEffect", match, (_, _, _, _) => ())
  on((registry, usage) => {
    register(registry, loss, usage)->ignore
    read(registry, Sample)
  })
}

let show = (key, ~options=?): guidance => Show([authoredAlert(key, ~options?)])

type targetSource = Casts(castMatch) | Markers(markerMatch)
type targetResult<'state> = {...EncounterDefinition.decision<'state>, localState: memory}
type targetRule<'state, 'match> = {
  match: 'match,
  delayMs: float,
  suppressMs: float,
  task: pendingTask<context<'state, targetEvent>>,
  preRun: context<'state, targetEvent> => memory,
  updateState?: context<'state, targetEvent> => 'state,
  postRun: context<'state, targetEvent> => targetResult<'state>,
}
external packTargets: targetRule<'state, 'match> => handler = "%identity"

let onTargets = (id, source, ~afterFirstMs, ~suppressMs, ~cancelOn=?, ~onStart=?, decide) => {
  if afterFirstMs >= suppressMs {
    JsError.throwWithMessage("Target collection must finish before suppression ends")
  }
  let install = (kind, match) => {
    // Admission owns the first row. Only rows inside this window can amend it.
    let first = ({event}: context<_, targetEvent>) => {
      let memory = dict{"open": "1"}
      addTarget("", memory, event)
      memory
    }
    let collect = ({event, localState}: context<_, targetEvent>) => {
      let memory = Dict.copy(localState)
      addTarget("", memory, event)
      memory
    }
    let postRun = ({state, localState, world}: context<_, targetEvent>) => {
      let marked =
        world.player.id
        ->Option.filter(_ => Dict.size(localState) > 1)
        ->Option.map(id => Dict.has(localState, id))
      let {?alerts, ?diagnostic, ?state, ?retract}: EncounterDefinition.decision<_> = decide(
        state,
        marked,
      )
      {localState: dict{}, ?alerts, ?diagnostic, ?state, ?retract}
    }
    let reaction = packTargets({
      match,
      delayMs: afterFirstMs,
      suppressMs,
      task: {cancelOn: ?cancelOn},
      preRun: first,
      updateState: ?(onStart->Option.map(f => ({state}: context<_, _>) => f(state))),
      postRun,
    })
    let later = packPassive({
      match,
      condition: ({localState}) => Dict.has(localState, "open"),
      collect,
    })
    let events = dict{}
    events->Dict.set(kind, [later, reaction])
    bind({id, condition: _ => true, events})
  }
  switch source {
  | Casts(match) => install("StartsUsing", match)
  | Markers(match) => install("headMarker", match)
  }
}
