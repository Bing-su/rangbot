open EncounterDefinition

// Mapped values may include unit or None. Keep JSON-safe evidence in the
// mechanic and apply the author's table only when reading it.
type memory = dict<unknown>
external store: 'value => unknown = "%identity"
type history = {facts: memory, phase?: string, called: bool}
type context<'state, 'event> = MechanicHandler.sharedContext<history, 'state, 'event>
let initial = (): history => {facts: dict{}, called: false}

type lifetime<'state> =
  | Consume
  | OncePerPhase({phase: 'state => option<string>, cancelOn: taskCancellation})
type window<'state> = {
  delayMs: float,
  cancelOn: option<taskCancellation>,
  resolve: (history, WorldState.queries) => MechanicHandler.sharedDecision<history, 'state>,
}
type mode<'state> =
  | Passive
  | Active({phase?: 'state => option<string>, window?: window<'state>})

type collector = {
  install: 'state. (string, mode<'state>) => MechanicHandler.handler<history>,
}
type usage = Lead | Sample
type registration = {slot: string, usage: usage}
type registry = Map.t<collector, registration>
type t<'value> = (registry, usage) => (memory, WorldState.queries) => option<'value>

let collector = (~accept=?, kind, match, write) => {
  let install = (slot, mode) => {
    let record = (history, event, world) => {
      {...history, facts: write(slot, history.facts, event, world)}
    }
    switch mode {
    | Passive =>
      MechanicHandler.handler(
        kind,
        {
          match,
          condition: ?(
            accept->Option.map(test =>
              ({event, world}: MechanicHandler.context<history, _>) => test(event, world)
            )
          ),
          collect: ({localState, event, world}) => record(localState, event, world),
        },
      )
    | Active({?phase, ?window}) =>
      let condition = ({state, localState, event, world}: context<_, _>) => {
        let active = switch phase {
        | None => true
        | Some(phase) =>
          phase(state)->Option.mapOr(false, key =>
            localState.phase != Some(key) || !localState.called
          )
        }
        active && accept->Option.mapOr(true, test => test(event, world))
      }
      let preRun = ({state, localState, event, world}: context<_, _>) => {
        let memory = switch phase {
        | None => localState
        | Some(phase) =>
          let key = phase(state)->Option.getOrThrow
          localState.phase == Some(key) ? localState : {...initial(), phase: key}
        }
        record(memory, event, world)
      }
      switch window {
      | None => MechanicHandler.shared(kind, {match, condition, preRun})
      | Some({delayMs, cancelOn, resolve}) =>
        MechanicHandler.shared(
          kind,
          {
            match,
            condition,
            preRun,
            delayMs: Fixed(delayMs),
            task: {policy: KeepPending, ?cancelOn},
            postRun: ({world, localState}) => resolve(localState, world),
          },
        )
      }
    }
  }
  {install: install}
}

let register = (registry: registry, source, usage) =>
  switch registry->Map.get(source) {
  // The leading input registers before its dependencies. A later read may reuse it.
  | Some(entry) => entry.slot
  | None =>
    let slot = Int.toString(registry->Map.size)
    registry->Map.set(source, {slot, usage})
    slot
  }

// One definition owns both ends of a slot. Its readers share the registration,
// while each mechanic supplies its own immutable snapshot.
let source = (
  ~accept=?,
  kind,
  match,
  ~schema: ZodSchema.t<'stored>,
  ~update: (option<'stored>, 'event, WorldState.queries) => 'stored,
  read,
) => {
  let load = (slot, facts: memory) =>
    facts->Dict.get(slot)->Option.map(value => ZodSchema.parse(schema, value))
  let write = (slot, facts, event, world) => {
    let next = update(load(slot, facts), event, world)
    CombatContext.collect(facts, slot, store(next))
  }
  let input = collector(~accept?, kind, match, write)
  (registry, usage) => {
    let slot = register(registry, input, usage)
    (memory, world) => read(load(slot, memory), world)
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
type guidanceFor<'value> = 'value => guidance

let outcome = (guidance: guidance, ~state=?): EncounterDefinition.decision<_> =>
  switch guidance {
  | MissingEvidence => {?state, diagnostic: InsufficientEvidence}
  | Silent => {state: ?state}
  | Show(alerts) => {?state, alerts}
  }

let evaluate = (input, decide: guidanceFor<_>) =>
  input->Option.mapOr(RaidTrigger.MissingEvidence, decide)

// A completed silent decision spends the same evidence as an announcement.
let resolve = (
  input,
  decide: guidanceFor<_>,
  ~onSuccess,
  ~onMissing,
): MechanicHandler.sharedDecision<history, _> => {
  let guidance = evaluate(input, decide)
  let localState = switch guidance {
  | MissingEvidence => onMissing
  | Silent | Show(_) => onSuccess()
  }
  let {?alerts, ?diagnostic} = outcome(guidance)
  {localState, ?alerts, ?diagnostic}
}

let handlers = (registry: registry, mode) => {
  let inputs = []
  registry->Map.forEachWithKey(({slot, usage}, collector) =>
    inputs->Array.push(collector.install(slot, mode(usage)))->ignore
  )
  inputs
}

// Install evidence first so a cast that supplies its own input sees the new value.
let installReader = (id, registry, mode, reaction) =>
  MechanicHandler.make(~id, ~initial, handlers(registry, _ => mode)->Array.concat([reaction]))

type reaction<'message> = {...MechanicMachine.output<'message>, consume?: bool}

let react = (~id, ~read: t<_>, ~react, inputs) => {
  let registry = Map.make()
  let sample = read(registry, Sample)
  let deliver = (history, message, env: MechanicMachine.environment<_>): MechanicMachine.decision<
    history,
    _,
  > => {
    let result: reaction<_> = react(sample(history.facts, env.world), message, env)
    let {?consume, ?alerts, ?diagnostic, ?retract, ?timers} = result
    let localState = consume == Some(true) ? Some(initial()) : None
    {?localState, ?alerts, ?diagnostic, ?retract, ?timers}
  }
  MechanicMachine.make(
    ~id,
    ~initial,
    ~collectors=handlers(registry, _ => Passive),
    ~react=deliver,
    inputs,
  )
}

let consumeOnCast = (source: castSource<_>, id, ~read: t<_>, decide) => {
  let deliver = (value, abilityId, _) => {
    let input = value->Option.map(value => (source.decode(abilityId), value))
    let {?alerts, ?diagnostic} = outcome(evaluate(input, decide))
    {consume: true, ?alerts, ?diagnostic}
  }
  let receive = MechanicMachine.cast(source.match, id, (_, event, _) => Now(event.abilityId))
  react(~id, ~read, ~react=deliver, [receive])
}

let compile = (delayMs, prepare, id, lifetime, decide) => {
  let registry = Map.make()
  let read = prepare(registry, Lead)
  let deliver = (history, world) => {
    let input = read(history.facts, world)
    switch lifetime {
    | Consume => resolve(input, decide, ~onSuccess=initial, ~onMissing=initial())
    | OncePerPhase(_) =>
      resolve(input, decide, ~onMissing=history, ~onSuccess=() => {...history, called: true})
    }
  }
  let (phase, cancelOn) = switch lifetime {
  | Consume => (None, None)
  | OncePerPhase({phase, cancelOn}) => (Some(phase), Some(cancelOn))
  }
  let window = {delayMs, cancelOn, resolve: deliver}
  let mode = usage => Active({?phase, window: ?(usage == Lead ? Some(window) : None)})
  MechanicHandler.make(~id, ~initial, handlers(registry, mode))
}

type subject = registry => (memory, WorldState.queries) => option<string>
let player: subject = _ => (_, world) => world.player.id

// Selecting an actor adds its dependencies without changing which event starts the timer.
let select = (input: t<_>, read, subject: subject) =>
  (registry, usage) => {
    let sample = input(registry, usage)
    let actorId = subject(registry)
    (memory, world) =>
      switch (sample(memory, world), actorId(memory, world)) {
      | (Some(rows), Some(id)) => read(rows, world, id)
      | _ => None
      }
  }

type effect = {targetId: string, effectId: string}
let optional = observation =>
  (registry, usage) => {
    let read = observation(registry, usage)
    (memory, world) => Some(read(memory, world))
  }

let idSchema = ZodSchema.text()
let idsSchema = ZodSchema.array(idSchema)

let latestId = (~accept=?, kind, match, identify, decode) =>
  source(
    ~accept?,
    kind,
    match,
    ~schema=idSchema,
    ~update=(_, event, _) => identify(event),
    (id, _) => id->Option.map(decode),
  )

let observeEffect = (~accept=?, eventKind: effectEvent, entries, matchEffectsOn) => {
  let effects = matchEffects(entries)
  let match: effectMatch = matchEffectsOn(Many(effects.keys))
  let kind = switch eventKind {
  | GainsEffect => "GainsEffect"
  | LosesEffect => "LosesEffect"
  }
  latestId(~accept?, kind, match, (event: effect) => event.effectId, effects.require)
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

let effectsSchema = ZodSchema.record(idSchema, idSchema)

let byTarget = entries => {
  let effects = matchEffects(entries)
  let match: effectMatch = {effectId: Many(effects.keys)}
  let update = (previous, event: effect, world: WorldState.queries) => {
    let rows = previous->Option.getOr(dict{})
    switch world.actor(Some(event.targetId)).id {
    | None => rows
    | Some(id) => CombatContext.collect(rows, id, event.effectId)
    }
  }
  let rows = source("GainsEffect", match, ~schema=effectsSchema, ~update, (rows, _) => rows)
  let read = (rows, _, id) => rows->Dict.get(id)->Option.map(effects.require)
  subject => select(rows, read, subject)
}

type endpoint = {id: string, buddy: string, name: string, tetherId: string}
let endpointSchema: ZodSchema.t<endpoint> = ZodSchema.strict({
  "id": ZodSchema.text(),
  "buddy": ZodSchema.text(),
  "name": ZodSchema.text(),
  "tetherId": ZodSchema.text(),
})
let endpointsSchema = ZodSchema.array(endpointSchema)

type tether = {id: string, sourceId: string, targetId: string, source: string, target: string}
type partnership<'value> = {
  id: string,
  role: Null.t<string>,
  name: string,
  link: 'value,
  others: array<(string, 'value)>,
}
let actorOf = (partnership: t<partnership<_>>): subject =>
  registry => {
    let read = partnership(registry, Sample)
    (memory, world) => read(memory, world)->Option.map(pair => pair.id)
  }

let partnerOf = (subject, entries) => {
  let links = matchTethers(entries)
  let match: tetherMatch = {id: Many(links.keys)}
  let update = (previous, event: tether, world: WorldState.queries) => {
    let rows: array<endpoint> = previous->Option.getOr([])
    switch (world.actor(Some(event.sourceId)).id, world.actor(Some(event.targetId)).id) {
    | (Some(a), Some(b)) if a != b =>
      // Preserve arrival order even for numeric actor IDs. On a repeated
      // link the source keeps its place and its former partner rejoins last.
      let endpoints = rows->Array.filter(row => row.id == a || (row.buddy != a && row.buddy != b))
      let record = (id, name, buddy) => {
        let row = {id, name, buddy, tetherId: event.id}
        let index = endpoints->Array.findIndex(previous => previous.id == id)
        if index < 0 {
          endpoints->Array.push(row)->ignore
        } else {
          endpoints[index] = row
        }
      }
      record(a, event.source, b)
      record(b, event.target, a)
      endpoints
    | _ => rows
    }
  }
  let read = (endpoints: array<endpoint>, world: WorldState.queries, me) =>
    endpoints
    ->Array.find(row => row.id == me)
    ->Option.map(({buddy, tetherId}) => {
      let partner = endpoints->Array.find(row => row.id == buddy)->Option.getOrThrow
      let others =
        endpoints->Array.filterMap(endpoint =>
          endpoint.id == me || endpoint.id == buddy
            ? None
            : Some((endpoint.name, links.require(endpoint.tetherId)))
        )
      {
        id: buddy,
        role: world.actor(Some(buddy)).role(None)->Null.fromOption,
        name: partner.name,
        link: links.require(tetherId),
        others,
      }
    })
  let input = source("Tether", match, ~schema=endpointsSchema, ~update, (rows, _) => rows)
  select(input, read, subject)
}

type targetedPlayers = {me: string, targets: array<string>}
let addTarget = (targets, event: targetEvent) =>
  EncounterActors.addDistinctPlayer(targets, event.targetId)->Option.getOr(targets)

let castTargets = (boss: enemy, abilityId) => {
  let match: castMatch = {source: boss.name, abilityId: One(abilityId)}
  let update = (previous, event, _) => addTarget(previous->Option.getOr([]), event)
  let read = (previous, world: WorldState.queries) =>
    world.player.id->Option.map(me => {me, targets: previous->Option.getOr([])})
  source("StartsUsing", match, ~schema=idsSchema, ~update, read)
}

let latest = (casts: castSource<_>) =>
  latestId("StartsUsing", casts.match, (event: castId) => event.abilityId, casts.decode)

let latestExecution = (casts: castSource<_>) =>
  latestId(
    "ActionExecution",
    casts.sameIdExecution,
    (event: castId) => event.abilityId,
    casts.decode,
  )

type markerEvent = {markerId: string}
let latestMarker = entries => {
  let markers = matchMarkers(entries)
  let match: markerMatch = {markerId: Many(markers.keys)}
  latestId("headMarker", match, (event: markerEvent) => event.markerId, markers.require)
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
type castEvent = {
  ...castId,
  castTimeMs: float,
  x?: CompassGeometry.logCoordinate,
  y?: CompassGeometry.logCoordinate,
}
type snapshot<'a> = {value?: 'a}
type delivery<'state, 'a> = MechanicHandler.delivery<history, 'state, castEvent, snapshot<'a>>

let delay = timing =>
  switch castDelay(timing) {
  | Fixed(ms) => Fixed(ms)
  | Computed(calculate) =>
    Computed(({event}: context<_, castEvent>) => calculate({event: {castTimeMs: event.castTimeMs}}))
  }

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
    switch (capture.value, atDeadline(state, localState.facts, world)) {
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
  installReader(
    id,
    registry,
    Active({}),
    MechanicHandler.shared(
      "StartsUsing",
      {
        match: attacks.match,
        condition: ?(condition->Option.map(test => ({state}: context<_, _>) => test(state))),
        suppressMs: ?suppressGroupMs,
        delayMs: delay(timing),
        updateState: ?(
          updateState->Option.map(update =>
            ({state, nowMs}: context<_, _>) => update(({state, nowMs}: receipt<_>))
          )
        ),
        capture: ({state, localState, world}) =>
          switch atStart(state, localState.facts, world) {
          // Omit missing evidence because undefined is not a JSON capture value.
          | None => ({}: snapshot<_>)
          | Some(value) => {value: value}
          },
        guard: ?(
          guard->Option.map(check =>
            ({state, capture}: delivery<_, _>) =>
              capture.value->Option.mapOr(true, locked => check(locked, state))
          )
        ),
        postRun: ctx => {
          let {?alerts, ?diagnostic, ?state, ?retract} = postRun(ctx)
          {?alerts, ?diagnostic, ?state, ?retract}
        },
      },
    ),
  )
}

type access = Once | Repeat
type assignmentTrigger = OnCast(castTime) | OnImpact

type consumption = OnAttempt | OnSuccess | Never
type castRule<'attack, 'value> = {
  id: string,
  on: EncounterDefinition.castSource<'attack>,
  at: EncounterDefinition.castTime,
  read: t<'value>,
  consume: consumption,
  decide: (('attack, option<'value>)) => MechanicHandler.output,
}

let attackReader = (
  id,
  casts: castSource<_>,
  input: t<_>,
  consume,
  trigger,
  ~suppressMs=?,
  ~cancelOn=?,
  decide,
) => {
  let registry = Map.make()
  let read = input(registry, Sample)
  let postRun = (
    {event, localState, world}: MechanicHandler.delivery<history, _, castEvent, _>,
  ): MechanicHandler.sharedDecision<history, _> => {
    let value = read(localState.facts, world)
    let {?alerts, ?diagnostic, ?retract}: MechanicHandler.output = decide((
      casts.decode(event.abilityId),
      value,
    ))
    let clear = switch consume {
    | OnAttempt => true
    | OnSuccess => diagnostic->Option.isNone
    | Never => false
    }
    {localState: clear ? initial() : localState, ?alerts, ?diagnostic, ?retract}
  }
  let add = (kind, match, delayMs) => {
    let reader = MechanicHandler.shared(
      kind,
      {
        match,
        ?suppressMs,
        delayMs,
        task: ?(cancelOn->Option.map(cancelOn => {cancelOn: cancelOn})),
        postRun,
      },
    )
    installReader(id, registry, Passive, reader)
  }
  switch trigger {
  | OnCast(timing) => add("StartsUsing", casts.match, delay(timing))
  | OnImpact => add("ActionExecution", casts.sameIdExecution, Fixed(0.0))
  }
}

let rule = ({id, on, at, read, consume, decide}: castRule<_, _>) =>
  attackReader(id, on, read, consume, OnCast(at), decide)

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
  let consume = switch access {
  | Once => OnSuccess
  | Repeat => Never
  }
  attackReader(
    id,
    casts,
    latest(assignments),
    consume,
    trigger,
    ~suppressMs?,
    ~cancelOn?,
    input => {
      let {?alerts, ?diagnostic} = outcome(decide(input))
      {?alerts, ?diagnostic}
    },
  )
}

let sequence = (casts: castSource<_>, ~limit) => {
  if limit < 1 {
    JsError.throwWithMessage("An observed sequence needs a positive limit")
  }
  let append = (previous, event: castId, _) => {
    // Retain one extra cast to distinguish overflow from an exactly full sequence.
    let ids = previous->Option.getOr([])
    ids->Array.length > limit ? ids : [...ids, event.abilityId]
  }
  let read = (previous, _) =>
    previous
    ->Option.filter(ids => ids->Array.length <= limit)
    ->Option.map(ids => ids->Array.map(casts.decode))
  source("StartsUsing", casts.match, ~schema=idsSchema, ~update=append, read)
}

type windowRule<'value> = {
  consume: (string, guidanceFor<'value>) => EncounterDefinition.trigger,
  oncePerPhase: 'state. (
    string,
    ~phase: 'state => option<string>,
    ~cancelOn: EncounterDefinition.taskCancellation,
    guidanceFor<'value>,
  ) => EncounterDefinition.trigger,
}

type windowStart<'value> = {
  ...windowRule<'value>,
  read: 'result. t<'result> => windowRule<'result>,
}
let window = (observation: t<_>, afterFirstMs): windowRule<_> => {
  consume: (id, decide) => compile(afterFirstMs, observation, id, Consume, decide),
  oncePerPhase: (id, ~phase, ~cancelOn, decide) =>
    compile(afterFirstMs, observation, id, OncePerPhase({phase, cancelOn}), decide),
}

let readWindow = (registerStart, afterFirstMs, sample: t<_>) => window((registry, usage) => {
    registerStart(registry, usage)
    sample(registry, Sample)
  }, afterFirstMs)

let on = (start: t<_>, ~afterFirstMs=0.0): windowStart<_> => {
  let {consume, oncePerPhase} = window(start, afterFirstMs)
  let registerStart = (registry, usage) => start(registry, usage)->ignore
  {consume, oncePerPhase, read: sample => readWindow(registerStart, afterFirstMs, sample)}
}

let onEffectLoss = (boss: enemy, effectId, ~read: t<_>) => {
  let match: effectMatch = {effectId: One(effectId), target: boss.name}
  let loss = collector("LosesEffect", match, (_, facts, _, _) => facts)
  readWindow((registry, usage) => register(registry, loss, usage)->ignore, 0.0, read)
}

let show = (key, ~options=?): guidance => Show([authoredAlert(key, ~options?)])

type targetSource = Casts(castMatch) | Markers(markerMatch)
type batch = {targets?: array<string>}
let closed = (): batch => {}
let onTargets = (id, source, ~afterFirstMs, ~suppressMs, ~cancelOn=?, ~onStart=?, decide) => {
  if afterFirstMs >= suppressMs {
    JsError.throwWithMessage("Target collection must finish before suppression ends")
  }
  let install = (kind, match) => {
    // Admission owns the first row. Only rows inside this window can amend it.
    let first = ({event}: MechanicHandler.sharedContext<batch, _, targetEvent>): batch => {
      targets: addTarget([], event),
    }
    let collect = ({event, localState}: MechanicHandler.context<batch, targetEvent>): batch => {
      targets: addTarget(localState.targets->Option.getOrThrow, event),
    }
    let postRun = (
      {state, localState, world}: MechanicHandler.delivery<batch, _, targetEvent, _>,
    ): MechanicHandler.sharedDecision<batch, _> => {
      let marked =
        localState.targets
        ->Option.filter(targets => targets->Array.length > 0)
        ->Option.flatMap(targets => world.player.id->Option.map(id => targets->Array.includes(id)))
      let {?alerts, ?diagnostic, ?state, ?retract}: EncounterDefinition.decision<_> = decide(
        state,
        marked,
      )
      {localState: closed(), ?alerts, ?diagnostic, ?state, ?retract}
    }
    let reaction = MechanicHandler.shared(
      kind,
      {
        match,
        delayMs: Fixed(afterFirstMs),
        suppressMs,
        task: {cancelOn: ?cancelOn},
        preRun: first,
        updateState: ?(
          onStart->Option.map(f =>
            ({state}: MechanicHandler.sharedContext<batch, _, _>) => f(state)
          )
        ),
        postRun,
      },
    )
    let later = MechanicHandler.handler(
      kind,
      {
        match,
        condition: ({localState}: MechanicHandler.context<batch, targetEvent>) =>
          localState.targets->Option.isSome,
        collect,
      },
    )
    MechanicHandler.make(~id, ~initial=closed, [later, reaction])
  }
  switch source {
  | Casts(match) => install("StartsUsing", match)
  | Markers(match) => install("headMarker", match)
  }
}
