module Input = SessionInput
module Lifecycle = SessionLifecycle
module Execution = ActionExecutions

open SessionFrame
type state = SessionFrame.t
type contexts = SessionInitialize.contexts
type cues = SessionTimelineCues.timelineCues
type structuredUpdate = {session: state, cues: option<cues>}

@get external playerId: Input.t => string = "playerId"
@get external playerName: Input.t => option<string> = "playerName"
@get external zoneId: Input.t => string = "zoneId"
@get external inputJob: Input.t => int = "job"
@get external inputParsed: Input.t => Input.logParse = "parsed"
@get external inputMessages: Input.t => array<Input.message> = "messages"
@get external charId: Input.overlayEvent => float = "charID"
@get external overlayZone: Input.overlayEvent => float = "zoneID"
@send external toBase16: (float, @as(16) _) => string = "toString"
@val @scope("Object") external updateContext: (dict<unit>, state, contexts) => state = "assign"
@val @scope("Object") external freeze: 'value => 'value = "freeze"

type zoneValidator
type inputValidator
type validators = {zoneIdentifier: zoneValidator, inputSchema: inputValidator}
@module("./SessionCodecs.res.js") external validators: validators = "sessionSchemas"
@send external validateZone: (zoneValidator, string) => string = "parse"
@send external validateInput: (inputValidator, unknown) => Input.raw = "parse"
@module("../ActorIdentity.res.js")
external normalizeActorId: string => option<string> = "normalizeActorId"

let create = SessionInitialize.create
@module("./SessionStructuredTimeline.res.js")
external updateStructured: (state, state, Input.t) => structuredUpdate = "updateStructured"

let receipt = (input: Input.t): WorldLog.receipt => {
  elapsedMs: input.elapsedMs,
  sequence: input.sequence,
}
let source = (input: Input.t, kind): WorldState.source => {
  elapsedMs: input.elapsedMs,
  sequence: input.sequence,
  kind,
}
let playerReceipt = (current: state): WorldState.playerReceipt => {
  elapsedMs: current.elapsedMs,
  sequence: current.sequence,
}

let isActionEffect = event =>
  event->Option.mapOr(false, (event: Input.logEvent) =>
    event.kind == "Ability" || event.kind == "NetworkAOEAbility"
  )
external actionValue: option<Input.logEvent> => Execution.effect = "%identity"
external executionFields: Execution.effect => Execution.fields = "%identity"
external orderCursor: state => InputOrder.cursor = "%identity"
external inputClock: Input.t => InputOrder.observation = "%identity"

// Discard pending encounter work while callers decide which observations to retain.
let resetEncounter = current => {
  ...current,
  cleared: true,
  logRuleState: Map.make(),
  logRuleTasks: [],
  outputOwners: Map.make(),
  positionRequests: [],
  sharedState: Some(freeze(Dict.make())),
  mechanicOwner: None,
  rounds: MechanicRounds.clear(current.rounds),
  rootActorId: None,
  defeatedActorId: None,
  pending: [],
}

let updateZone = (current: state, value) => {
  let zoneId = validateZone(validators.zoneIdentifier, value)
  if Some(zoneId) == current.zoneId {
    current
  } else {
    {
      ...resetEncounter(current),
      job: None,
      playerId: None,
      playerName: None,
      role: None,
      world: WorldState.empty,
      sourceChange: Some(Lifecycle.TerritoryChanged),
      zoneId: Some(zoneId),
    }
  }
}

let enterZone = (current: state, zoneId) => {
  let next = updateZone(current, zoneId)
  {
    ...next,
    cleared: true,
    initialZonePending: false,
    job: None,
    playerId: None,
    playerName: None,
    role: None,
    sourceChange: Some(next.sourceChange->Option.getOr(Lifecycle.TerritoryNotice)),
    world: WorldState.empty,
  }
}

// Source representations share missing-player detection and cancellation.
let updatePlayer = (current: state, id, name) => {
  let playerId = normalizeActorId(id)
  let playerName = playerId->Option.flatMap(_ => name->Option.filter(name => name != ""))
  let changed = current.playerId != playerId
  if playerId->Option.isNone || (current.playerId->Option.isSome && changed) {
    {
      ...resetEncounter(current),
      job: None,
      playerId,
      playerName,
      role: None,
      sourceChange: Some(Lifecycle.PlayerInvalidated),
      world: WorldState.observePlayer(
        WorldState.clearPlayer(current.world, LostOrReplaced),
        playerId,
        playerReceipt(current),
      ),
    }
  } else if changed {
    {
      ...current,
      job: None,
      playerId,
      playerName,
      role: None,
      world: WorldState.observePlayer(
        WorldState.clearPlayer(current.world, Established),
        playerId,
        playerReceipt(current),
      ),
    }
  } else {
    {...current, playerName}
  }
}

let applyLog = (current: state, input, parsed: Input.logParse) =>
  switch parsed {
  | Invalid(_) => JsError.throwWithMessage("Invalid supported ACT log line")
  | Event({event: Zone({zoneId})}) => enterZone(current, zoneId)
  | Event({event: Player({playerId, name})}) => updatePlayer(current, playerId, Some(name))
  | Event({event: PlayerStats({job})}) => {
      ...current,
      world: WorldState.observeLocalJob(current.world, job, receipt(input), PlayerStats),
    }
  | Event({event: Party(_) as event}) if current.zoneId->Option.isSome => {
      ...current,
      world: WorldState.observePartyList(current.world, receipt(input), event->LogInput.eventView),
    }
  | _ => current
  }

let applyMessage = (current: state, message: option<Input.message>) => {
  let current = {...current, messages: freeze(message->Option.mapOr([], value => [value]))}
  switch message {
  | Some({event}) if event.eventType == "ChangeZone" =>
    enterZone(current, toBase16(overlayZone(event)))
  | Some({event}) if event.eventType == "ChangePrimaryPlayer" =>
    updatePlayer(
      current,
      toBase16(charId(event)),
      event.charName->Option.flatMap(Nullable.toOption),
    )
  | _ => current
  }
}

let observeNumberedLog = (current: state, input) => {
  let messages = inputMessages(input)
  let parsed = inputParsed(input)
  let observation = switch messages->Array.get(0) {
  | Some(message) if message.event.eventType == "LogLine" =>
    switch messages->Array.get(1) {
    | Some(message) => Some(message)
    | None => OverlayInput.fromObservation(parsed)
    }
  | original => original
  }
  let world = WorldState.observe(current.world, source(input, Log), observation)
  let logEvent = LogInput.observation(parsed)
  let world = switch logEvent {
  | Some(event) if current.zoneId->Option.isSome =>
    WorldState.observeActor(world, event, receipt(input))
  | _ => world
  }
  applyLog({...current, messages, record: input.record, world, logEvent}, input, parsed)
}

let applyInput = (current: state, event: Input.t) =>
  switch event.kind {
  | "sourceLost" => {
      ...resetEncounter(current),
      initialZonePending: false,
      job: None,
      playerId: None,
      playerName: None,
      role: None,
      sourceChange: Some(Lifecycle.SourceLost),
      world: WorldState.empty,
      zoneId: None,
    }
  | "reset" => {...resetEncounter(current), sourceChange: Some(Lifecycle.Reset)}
  | "log" => observeNumberedLog(current, event)
  | "overlayEvent" =>
    applyMessage(
      {
        ...current,
        world: WorldState.observe(current.world, source(event, OverlayEvent), event.message),
      },
      event.message,
    )
  | "zoneSnapshot" if current.initialZonePending => {
      ...updateZone(current, zoneId(event)),
      initialZonePending: false,
    }
  | "playerSnapshot" =>
    let next = updatePlayer(current, playerId(event), playerName(event))
    {
      ...next,
      world: WorldState.observeLocalJob(next.world, inputJob(event), receipt(event), Repository),
    }
  | "combatStateUnavailable" => // Missing evidence does not simulate a combat transition.
    {...current, world: WorldState.withdrawCombat(current.world)}
  | "jobGaugeUnavailable" => {...current, world: WorldState.withdrawGauge(current.world)}
  | "partyRosterUnavailable" => {
      ...current,
      world: WorldState.withdrawRoster(current.world, receipt(event), event.observationIssue),
    }
  | _ => current
  }

let advance = (current: state, event: Input.t) => {
  let received = {
    ...current,
    alerts: [],
    alertChanges: [],
    cleared: false,
    contentFailures: [],
    ruleTrace: [],
    elapsedMs: event.elapsedMs,
    inputKind: Some(event.kind),
    logEvent: None,
    messages: freeze([]),
    encounterReset: None,
    record: None,
    sequence: Some(event.sequence),
    sourceChange: None,
  }
  let next = applyInput(received, event)
  switch WorldState.playerJob(next.world, next.elapsedMs) {
  | ActorView.Available({observation, definition}) => {
      ...next,
      job: Some(observation.job),
      role: definition->Option.flatMap(definition => definition.combatRole),
    }
  | _ => {...next, job: None, role: None}
  }
}

let observeExecution = (current: state) => {
  // Territory notices can reuse the previous instance's caster and action sequence.
  let history = current.sourceChange->Option.isNone ? current.actionExecutions : Map.make()
  let clear = () => {...current, actionExecutions: history, actionObservation: None}
  if current.zoneId != Some(current.encounter.zoneId) || !isActionEffect(current.logEvent) {
    clear()
  } else {
    let effect = actionValue(current.logEvent)
    let identity = Execution.actionExecutionIdentity(executionFields(effect))
    let (source, ability, _) = identity
    let timelineTracks = switch current.structured {
    | Some(structured) =>
      structured.signalKinds->Set.has("Ability") &&
        TimelineSubscription.tracksAbilityExecution(
          structured.abilityExecutionFilter,
          source,
          ability,
        )
    | None => false
    }
    if (
      timelineTracks ||
      current.executionAbilityIds->Option.mapOr(true, ids => ids->Set.has(ability))
    ) {
      let next = Execution.firstExecution(history, effect, identity)
      switch next.execution {
      | Some(execution) => {
          ...current,
          actionExecutions: next.history,
          actionObservation: Some({execution: execution}),
        }
      | None => {
          ...current,
          actionObservation: timelineTracks ? Some({skipTimelineAbility: true}) : None,
        }
      }
    } else {
      clear()
    }
  }
}

@module("../timeline/TimelineRuntime.res.js") @scope("timelineRuntime")
external forecast: (SessionTimelineCues.frame, float) => array<TimelineState.upcomingRow> =
  "upcoming"
@module("../timeline/TimelineDisplay.res.js")
external displayFrame: SessionTimelineCues.frame => array<TimelineDisplay.displayRow> =
  "timelineDisplay"

let authorSequence = alert => alert.authorOrder->Option.mapOr(-1.0, order => order.sequence)
let authorOrder = alert => alert.authorOrder->Option.mapOr(-1.0, order => order.order)
let orderAlerts = (left, right) => {
  let due = left.dueMs -. right.dueMs
  let sequence = authorSequence(left) -. authorSequence(right)
  if !Ordering.isEqual(due) {
    due
  } else if !Ordering.isEqual(sequence) {
    sequence
  } else {
    authorOrder(left) -. authorOrder(right)
  }
}

let deliver = (current: state) => {
  let (alerts, pending) =
    current.pending->Array.partition(alert => alert.dueMs <= current.elapsedMs)
  alerts->Array.sort(orderAlerts)
  {...current, alerts, pending}
}

// Direct input and routed observations run lifecycle, timeline, rules and delivery in the same order.
let finishStep = (current: state, previous, event: Input.t) => {
  let lifecycle = current->observeExecution->SessionActorLifecycle.update
  let invalidated = current.sourceChange->Option.isSome || lifecycle.encounterReset->Option.isSome
  let lifecycle = invalidated ? {...lifecycle, positionSequenceFloor: event.sequence} : lifecycle
  let {session, cues} = updateStructured(lifecycle, previous, event)
  deliver(SessionRules.apply(session, previous, event, cues))
}

let stepPrepared = (previous, event) => {
  if InputOrder.regressed(orderCursor(previous), inputClock(event)) {
    JsError.RangeError.throwWithMessage("Session input is out of order")
  }
  finishStep(advance(previous, event), previous, event)
}
let step = (previous, input) =>
  stepPrepared(previous, input->validateInput(validators.inputSchema, _)->Input.prepare)

// The router observes source evidence once. Each encounter owns its effects and old frame.
let stepObserved = (previous: state, observation: state, event) => {
  let base = Lifecycle.resetsEncounter(observation.sourceChange)
    ? resetEncounter(previous)
    : previous
  let current = {
    ...base,
    elapsedMs: observation.elapsedMs,
    sequence: observation.sequence,
    inputKind: observation.inputKind,
    zoneId: observation.zoneId,
    sourceChange: observation.sourceChange,
    initialZonePending: observation.initialZonePending,
    world: observation.world,
    job: observation.job,
    playerId: observation.playerId,
    playerName: observation.playerName,
    role: observation.role,
    record: observation.record,
    messages: observation.messages,
    logEvent: observation.logEvent,
    cleared: observation.cleared,
    encounterReset: None,
    alerts: [],
    alertChanges: [],
    contentFailures: [],
    ruleTrace: [],
    positionRequests: [],
  }
  finishStep(current, previous, event)
}
let setContext = (current: state, context) =>
  updateContext(Dict.make(), current, SessionInitialize.contexts(context, current.encounter))

type constructor = (unknown, option<context>) => state
type upcoming = (state, option<float>) => array<TimelineUpcoming.previewRow>
let upcoming: upcoming = (current: state, limit) =>
  current.structured->Option.mapOr([], structured =>
    forecast(structured.frame, limit->Option.getOr(9_007_199_254_740_991.0))->Array.map(
      TimelineUpcoming.upcomingPreview,
    )
  )
let display = (current: state) =>
  current.structured->Option.mapOr([], structured => displayFrame(structured.frame))
type api = {
  create: constructor,
  setContext: (state, context) => state,
  step: (state, unknown) => state,
  stepPrepared: (state, Input.t) => state,
  stepObserved: (state, state, Input.t) => state,
  upcoming: upcoming,
  display: state => array<TimelineDisplay.displayRow>,
}

let session: api = {create, setContext, step, stepPrepared, stepObserved, upcoming, display}
