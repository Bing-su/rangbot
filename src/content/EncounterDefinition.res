// The engine binds these definitions to the same validated catalogs and timeline plans.
type factory = EncounterCompiler.factory
type trigger
// A shared action has no target. Static outputs work in either context.
type warning<'context>
type withTarget
type withoutTarget
type warningOutput = warning<withTarget>
type authoredAlert

@unboxed
type abilities = One(string) | Many(array<string>)

@unboxed
type zones = Zone(string) | Zones(array<string>)

type rootEvent = {
  kind: string,
  sourceId: option<string>,
  targetId: option<string>,
  abilityId: option<string>,
  npcId: option<string>,
  npcYellId: option<string>,
}
type executionMatch = {abilityId: abilities, source?: string, phase?: string}
type castMatch = {
  abilityId: abilities,
  source?: string,
  target?: string,
  targetIndex?: int,
  phase?: string,
}
// A caster-only selector can be reused on casts and individual hits, never the reverse.
let asCastMatch = ({abilityId, ?source, ?phase}: executionMatch): castMatch => {
  abilityId,
  ?source,
  ?phase,
}

type combatTransition = | @as("entered") Entered | @as("left") Left | @as("changed") Changed
type resetRule
type combatReset = {combatTransition: combatTransition}
type actorControl = ActorControl
type actorControlMatch = {
  command: abilities,
  data0?: abilities,
  data1?: abilities,
  data2?: abilities,
}
type actorControlReset = {eventKind: actorControl, match: actorControlMatch}
external logCombatReset: combatReset => resetRule = "%identity"
external controlReset: actorControlReset => resetRule = "%identity"
let combatReset = transition => logCombatReset({combatTransition: transition})
let actorControlReset = command =>
  controlReset({eventKind: ActorControl, match: {command: command}})

type definition<'state> = {
  id: string,
  zoneId: zones,
  initialState?: unit => 'state,
  rootActor?: rootEvent => option<string>,
  resetOn?: array<resetRule>,
  settings?: EncounterSettings.definition,
  triggers?: array<trigger>,
}
type severity = RuleTask.severity = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm
@unboxed
type messageValue = Text(string) | Numeric(float)
// Unlike authoredAlert, these declarations leave unspecified speech and timing to the consumer.
type presentation = {
  messageKey: string,
  severity?: severity,
  speechKey?: string,
  display?: bool,
  durationMs?: float,
  sound?: string,
  icon?: string,
  instruction?: Instruction.scene,
  values?: dict<messageValue>,
}
external explicitAlert: presentation => authoredAlert = "%identity"
type dynamicPresentation = {messageKey: string, resolve: WorldState.queries => presentation}
external dynamicAlert: dynamicPresentation => authoredAlert = "%identity"

type calloutOptions = {
  id?: string,
  severity?: severity,
  speechKey?: string,
  durationMs?: float,
  expiresAtMs?: float,
  countdownMs?: float,
  values?: dict<string>,
}

let info: calloutOptions = {severity: Info}
let alarm: calloutOptions = {severity: Alarm}

external compilerInput: definition<'state> => EncounterCompiler.definition = "%identity"
let define = definition => EncounterCompiler.create(compilerInput(definition))
// Static alerts and runtime cues share the engine's authored alert slot.
external staticAlert: Callouts.alert => authoredAlert = "%identity"
external resolvedCue: Responses.cueAlert => authoredAlert = "%identity"
external sharedResponse: Responses.response<unknown> => warning<'context> = "%identity"
external castResponse: Responses.response<'event> => warningOutput = "%identity"

// Object.assign applies every own property, including undefined. Only forward authored fields.
let calloutFields = (options: calloutOptions): Callouts.options => {
  let fields: Callouts.options = {}
  let fields = options.id->Option.mapOr(fields, id => {...fields, id})
  let fields = options.speechKey->Option.mapOr(fields, speechKey => {...fields, speechKey})
  let fields = options.durationMs->Option.mapOr(fields, durationMs => {...fields, durationMs})
  let fields = options.expiresAtMs->Option.mapOr(fields, expiresAtMs => {...fields, expiresAtMs})
  let fields = options.countdownMs->Option.mapOr(fields, countdownMs => {...fields, countdownMs})
  let fields = options.severity->Option.mapOr(fields, severity => {...fields, severity})
  switch options.values {
  | None => fields
  | Some(text) =>
    let values =
      text->Dict.toArray->Array.map(((key, value)) => (key, RuleTask.Text(value)))->Dict.fromArray
    {...fields, values}
  }
}
let authoredAlert = (key, ~options=?) =>
  staticAlert(Callouts.callout(key, options->Option.map(calloutFields)))
let tankCleaveCue = () => resolvedCue(Responses.tankCleaveCue())
external castAlert: authoredAlert => warning<'context> = "%identity"

let callout = (key, ~options=?) => castAlert(authoredAlert(key, ~options?))

type silent = {speechKey: option<string>}
@val @scope("Object") external withSpeech: (authoredAlert, silent) => authoredAlert = "assign"

let silentAlert = (key, options) => withSpeech(authoredAlert(key, ~options), {speechKey: None})

type messageValues = {values: dict<messageValue>}
@val @scope("Object")
external assignValues: (dict<unit>, authoredAlert, messageValues) => authoredAlert = "assign"
let withValues = (alert, values) => assignValues(Dict.make(), alert, {values: values})

let aoe = (~options=?, ()) =>
  sharedResponse(Responses.responses.aoe(options->Option.map(calloutFields)))
let spread = (~options=?, ()) =>
  sharedResponse(Responses.responses.spread(options->Option.map(calloutFields)))
let tankBuster = (~options=?, ()) =>
  castResponse(Responses.responses.tankBuster(options->Option.map(calloutFields)))

type swapOptions = Responses.swapOptions
let tankBusterSwap = (~options=?, ()) => castResponse(Responses.responses.tankBusterSwap(options))
let stack = (~options=?, ()) =>
  castResponse(Responses.responses.stack(options->Option.map(calloutFields)))
let tankCleave = (~options=?, ()) =>
  castResponse(Responses.responses.tankCleave(options->Option.map(calloutFields)))
let getBehind = (~options=?, ()) =>
  sharedResponse(Responses.responses.getBehind(options->Option.map(calloutFields)))

let timeline = (~id, ~zoneId) => define({id, zoneId: Zone(zoneId)})

let casts = (~id, ~zoneId, triggers) => define({id, zoneId: Zone(zoneId), triggers})

type abilityEvent = | @as("StartsUsing") StartsUsing | @as("ActionEffect") ActionEffect
type executionEvent = ActionExecution
type effectEvent = | @as("GainsEffect") GainsEffect | @as("LosesEffect") LosesEffect
type effectMatch = {effectId: abilities, source?: string, target?: string}
@unboxed
type diagnostic =
  | @as("insufficientEvidence") InsufficientEvidence
  | @as("position.invalidActor") InvalidPositionActor
  | @as("position.actorChanged") PositionActorChanged
  | @as("position.unobserved") PositionUnobserved
  | @as("position.invalidated") PositionInvalidated
  | @as("position.stale") PositionStale
  | @as("position.beforeWindow") PositionBeforeWindow
  | @as("position.heading") PositionHeadingMissing
  | EncounterDiagnostic(string)

let missingPosition = (reason: PositionEvidence.missingReason) =>
  switch reason {
  | InvalidActor => InvalidPositionActor
  | ActorChanged => PositionActorChanged
  | Unobserved => PositionUnobserved
  | Invalidated => PositionInvalidated
  | Stale => PositionStale
  | BeforeWindow => PositionBeforeWindow
  | Heading => PositionHeadingMissing
  }
type decision<'state> = {
  state?: 'state,
  alerts?: array<authoredAlert>,
  diagnostic?: diagnostic,
  retract?: array<string>,
}
let announce = (key, ~options=?, ~state=?, ~diagnostic=?): decision<'state> => {
  ?state,
  alerts: [authoredAlert(key, ~options?)],
  ?diagnostic,
}

let responseDecision = (result: Responses.output): decision<'state> =>
  switch result.alerts {
  | Some(alerts) => {alerts: alerts->Array.map(staticAlert)}
  | None => {}
  }

type response<'context, 'state> = {evaluate: 'context => decision<'state>}
external asResponse: response<'context, 'state> => warningOutput = "%identity"
@unboxed
type interval<'context> = Fixed(float) | Computed('context => float)
type taskPolicy = | @as("replacePending") ReplacePending | @as("keepPending") KeepPending
type taskCancellation = {triggerId: abilities}
type pendingTask<'context> = {
  key?: 'context => string,
  policy?: taskPolicy,
  cancelOn?: taskCancellation,
}
type triggerScope =
  | @as("encounter") Encounter
  | @as("phase") Phase
  | @as("territory") Territory

type logRule<'kind, 'match, 'context, 'state, 'result> = {
  id: string,
  scope?: triggerScope,
  eventKind: 'kind,
  match: 'match,
  condition?: 'context => bool,
  guard?: 'context => bool,
  delayMs?: interval<'context>,
  suppressMs?: interval<'context>,
  alert?: authoredAlert,
  response?: warningOutput,
  resolve?: 'context => dict<string>,
  task?: pendingTask<'context>,
  updateState?: 'context => 'state,
  postRun?: 'context => 'result,
}
type decisionRule<'kind, 'match, 'context, 'state> = logRule<
  'kind,
  'match,
  'context,
  'state,
  decision<'state>,
>
type optionalDecisionRule<'kind, 'match, 'context, 'state> = logRule<
  'kind,
  'match,
  'context,
  'state,
  option<decision<'state>>,
>
type effectRule<'context, 'state> = decisionRule<effectEvent, effectMatch, 'context, 'state>
external bindEffectDecision: optionalDecisionRule<
  effectEvent,
  effectMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindEffect: effectRule<'context, 'state> => trigger = "%identity"
type effectTargetMatch = {effectId: abilities, @as("target") targets: abilities}
external bindEffectTargets: decisionRule<
  effectEvent,
  effectTargetMatch,
  'context,
  'state,
> => trigger = "%identity"
type countedEffectMatch = {effectId: abilities, source?: string, count: abilities}
external bindCountedEffect: decisionRule<
  effectEvent,
  countedEffectMatch,
  'context,
  'state,
> => trigger = "%identity"

type abilityRule<'context, 'state> = decisionRule<abilityEvent, castMatch, 'context, 'state>
external bindAbility: abilityRule<'context, 'state> => trigger = "%identity"
@val @scope("Reflect") external hasEvaluator: (warningOutput, string) => bool = "has"
external outputAlert: warningOutput => authoredAlert = "%identity"

let warningRule = (
  eventKind,
  id,
  match,
  output,
  ~condition=?,
  ~task=?,
  ~delayMs=?,
  ~suppressMs=?,
) => {
  let rule: decisionRule<'kind, 'match, 'context, 'state> = {
    id,
    eventKind,
    match,
    ?condition,
    ?task,
    ?delayMs,
    suppressMs: ?(suppressMs->Option.map(value => Fixed(value))),
  }
  if hasEvaluator(output, "evaluate") {
    {...rule, response: output}
  } else {
    {...rule, alert: outputAlert(output)}
  }
}

let onGainsEffect = (id, match, output, ~condition=?, ~delayMs=?, ~suppressMs=?) =>
  bindEffect(warningRule(GainsEffect, id, match, output, ~condition?, ~delayMs?, ~suppressMs?))

let fixedWarningRule = (
  kind,
  id,
  match,
  output,
  ~condition=?,
  ~task=?,
  ~delayMs=?,
  ~suppressMs=?,
) => {
  let delayMs = delayMs->Option.map(value => Fixed(value))
  warningRule(kind, id, match, output, ~condition?, ~task?, ~delayMs?, ~suppressMs?)
}

let onLosesEffect = (id, match, output, ~condition=?, ~delayMs=?, ~suppressMs=?) =>
  bindEffect(fixedWarningRule(LosesEffect, id, match, output, ~condition?, ~delayMs?, ~suppressMs?))

type castTime = CastStart | AfterStart(float) | CastEnd | BeforeCastEnd(float)

let beforeCastEnds = leadMs => Computed(ReactionTiming.beforeCastEnds(leadMs))
let castDelay = timing =>
  switch timing {
  | CastStart => Fixed(0.0)
  | AfterStart(ms) => Fixed(ms)
  | CastEnd => beforeCastEnds(0.0)
  | BeforeCastEnd(ms) => beforeCastEnds(ms)
  }

let onCast = (id, match, output, ~condition=?, ~task=?, ~delayMs=?, ~suppressMs=?) =>
  bindAbility(
    warningRule(StartsUsing, id, match, output, ~condition?, ~task?, ~delayMs?, ~suppressMs?),
  )
type castChoice = {
  id: string,
  abilityId: string,
  alert: authoredAlert,
  reminder?: authoredAlert,
}

// Only the other cast supersedes an outstanding reminder. A duplicate cannot move it.
let castPairWithReminder = (~source, ~afterMs, first: castChoice, second: castChoice) => {
  let rulesFor = (choice: castChoice, other: castChoice) => {
    let match: castMatch = {source, abilityId: One(choice.abilityId)}
    [
      bindAbility({id: choice.id, eventKind: StartsUsing, match, alert: choice.alert}),
      bindAbility({
        id: choice.id ++ "-reminder",
        eventKind: StartsUsing,
        match,
        delayMs: Fixed(afterMs),
        task: {policy: KeepPending, cancelOn: {triggerId: One(other.id)}},
        alert: choice.reminder->Option.getOr(choice.alert),
      }),
    ]
  }
  rulesFor(first, second)->Array.concat(rulesFor(second, first))
}

let castFrom = source =>
  (id, abilityId, output, ~at=?) =>
    onCast(id, {source, abilityId}, output, ~delayMs=?at->Option.map(castDelay))
let onActionEffect = (id, match, output, ~condition=?, ~delayMs=?, ~suppressMs=?) =>
  bindAbility(
    fixedWarningRule(ActionEffect, id, match, output, ~condition?, ~delayMs?, ~suppressMs?),
  )

external bindAbilityDecision: optionalDecisionRule<
  abilityEvent,
  castMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindExecutionDecision: optionalDecisionRule<
  executionEvent,
  executionMatch,
  'context,
  'state,
> => trigger = "%identity"
type eventGroup<'events> = {id: string, events: 'events}
type matchedEventGroup<'match, 'events> = {...eventGroup<'events>, match: 'match}
external bindEventGroup: eventGroup<'events> => trigger = "%identity"
external bindMatchedEventGroup: matchedEventGroup<'match, 'events> => trigger = "%identity"

type castAndExecution<'context, 'state> = {
  id: string,
  source: string,
  phase?: string,
  castAbilityId: abilities,
  actionAbilityId?: abilities,
  suppressMs?: interval<'context>,
  updateState: 'context => 'state,
}

module CastActionGroup = {
  type sharedMatch = {source: string, phase?: string}
  type handler<'context, 'state> = {
    match: castMatch,
    updateState: 'context => 'state,
  }
  type events<'context, 'state> = {
    @as("StartsUsing") cast: handler<'context, 'state>,
    @as("ActionExecution") execution: handler<'context, 'state>,
  }
  type rule<'context, 'state> = {
    id: string,
    match: sharedMatch,
    suppressMs?: interval<'context>,
    events: events<'context, 'state>,
  }
  external bind: rule<'context, 'state> => trigger = "%identity"
}

let observeCastAndExecution = (rule: castAndExecution<'context, 'state>) => {
  let handler = (abilityId): CastActionGroup.handler<'context, 'state> => {
    match: {abilityId: abilityId},
    updateState: rule.updateState,
  }
  CastActionGroup.bind({
    id: rule.id,
    match: {source: rule.source, phase: ?rule.phase},
    suppressMs: ?rule.suppressMs,
    events: {
      cast: handler(rule.castAbilityId),
      execution: handler(rule.actionAbilityId->Option.getOr(rule.castAbilityId)),
    },
  })
}

type sourceCastMatch = {source: string}
external bindSourceCast: decisionRule<abilityEvent, sourceCastMatch, 'context, 'state> => trigger =
  "%identity"
external bindActorControl: decisionRule<
  actorControl,
  actorControlMatch,
  'context,
  'state,
> => trigger = "%identity"
type extraControl = ActorControlExtra
type extraControlMatch = {category: abilities, param1?: abilities, param2?: abilities}
external bindExtraControl: decisionRule<
  extraControl,
  extraControlMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindExtraControlDecision: optionalDecisionRule<
  extraControl,
  extraControlMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindExecution: decisionRule<executionEvent, executionMatch, 'context, 'state> => trigger =
  "%identity"
type executionCheck<'state, 'world> = {
  event: ActionExecutions.execution,
  state: 'state,
  world: 'world,
  nowMs: float,
}
external bindExecutionWarning: decisionRule<
  executionEvent,
  executionMatch,
  executionCheck<'state, 'world>,
  unit,
> => trigger = "%identity"
external asTargetWarning: warning<withoutTarget> => warningOutput = "%identity"
let onActionExecution = (
  id,
  match: executionMatch,
  output,
  ~condition=?,
  ~task=?,
  ~delayMs=?,
  ~suppressMs=?,
) => {
  bindExecutionWarning(
    fixedWarningRule(
      ActionExecution,
      id,
      match,
      asTargetWarning(output),
      ~condition?,
      ~task?,
      ~delayMs?,
      ~suppressMs?,
    ),
  )
}

type abilitySourceMatch = {abilityId: abilities, @as("source") sources: abilities}
external bindExecutionSources: decisionRule<
  executionEvent,
  abilitySourceMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindAbilitySources: decisionRule<
  abilityEvent,
  abilitySourceMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindAbilitySourcesDecision: optionalDecisionRule<
  abilityEvent,
  abilitySourceMatch,
  'context,
  'state,
> => trigger = "%identity"

type captured<'value> = {capture: 'value}
type capturedDecision<'context, 'value, 'state> = {
  capture: 'context => 'value,
  postRun: captured<'value> => decision<'state>,
}
@val @scope("Object")
external addCapture: (
  dict<unit>,
  decisionRule<executionEvent, executionMatch, 'context, 'state>,
  capturedDecision<'context, 'value, 'state>,
) => trigger = "assign"
let bindCapturedExecution = (rule, decision) => addCapture(Dict.make(), rule, decision)

type positionWatch<'context, 'state> = {
  intervalMs: float,
  timeoutMs: float,
  until: 'context => bool,
  onExpire?: 'context => decision<'state>,
}
type positionRule<'kind, 'match, 'context, 'state, 'result, 'capture> = {
  ...logRule<'kind, 'match, 'context, 'state, 'result>,
  capture?: 'context => 'capture,
  request?: 'context => option<PositionQueryFields.request>,
  watch?: positionWatch<'context, 'state>,
}
type optionalPositionRule<'kind, 'match, 'context, 'state, 'capture> = positionRule<
  'kind,
  'match,
  'context,
  'state,
  option<decision<'state>>,
  'capture,
>
type positionCast<'context, 'state, 'capture> = positionRule<
  abilityEvent,
  castMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
>
external bindPositionCastDecision: optionalPositionRule<
  abilityEvent,
  castMatch,
  'context,
  'state,
  'capture,
> => trigger = "%identity"
external bindPositionExecutionDecision: optionalPositionRule<
  executionEvent,
  executionMatch,
  'context,
  'state,
  'capture,
> => trigger = "%identity"
external bindPositionCastSourcesDecision: optionalPositionRule<
  abilityEvent,
  abilitySourceMatch,
  'context,
  'state,
  'capture,
> => trigger = "%identity"
external bindPositionCast: positionCast<'context, 'state, 'capture> => trigger = "%identity"
external bindPositionExecution: positionRule<
  executionEvent,
  executionMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindEffectPositionDecision: optionalPositionRule<
  effectEvent,
  effectMatch,
  'context,
  'state,
  'capture,
> => trigger = "%identity"
external bindEffectPosition: positionRule<
  effectEvent,
  effectMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindCountedPosition: positionRule<
  effectEvent,
  countedEffectMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindExtraPosition: positionRule<
  extraControl,
  extraControlMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"

type instancedExtraControl<'event, 'state, 'capture, 'receipt, 'execution, 'guard, 'result> = {
  id: string,
  eventKind: extraControl,
  match: extraControlMatch,
  condition: 'receipt => bool,
  instance: 'event => string,
  capture: 'receipt => 'capture,
  delayMs: interval<'execution>,
  guard?: 'guard => bool,
  postRun: 'result => decision<'state>,
}
external bindInstancedExtraControl: instancedExtraControl<
  'event,
  'state,
  'capture,
  'receipt,
  'execution,
  'guard,
  'result,
> => trigger = "%identity"

type targetWorld = WorldState.queries
type targetEvent = {targetId: string}
type targetContext = {event: targetEvent, world: targetWorld}
let isTarget = ({event, world}: targetContext) => world.player.matches(Some(event.targetId))
let classifyTarget = Responses.classifyTarget

type cleansePlayer = {hasCapability: string => bool}
type cleanseWorld = {player: cleansePlayer}
type cleanseEvent = {target: string}
type cleanseContext = {event: cleanseEvent, world: cleanseWorld}
let canCleanse = ({world}: cleanseContext) => world.player.hasCapability("cleanse")
let cleanseTarget = ({event}: cleanseContext) => dict{"player": event.target}

type targetedEffect = {...StatusEffects.identity, target: string, durationMs: float}
type targetedEffectContext = {event: targetedEffect, world: targetWorld}
let isEffectTarget = ({event, world}: targetedEffectContext) =>
  world.player.matches(Some(event.targetId))
let beforeExpiry = leadMs => Computed(
  ({event}: targetedEffectContext) => ReactionTiming.remaining(event.durationMs, leadMs),
)

module EffectReminder = {
  type context<'state> = {...targetedEffectContext, state: 'state}

  let isTarget = ({event, world}: context<'state>) => isEffectTarget({event, world})
  let beforeExpiry = leadMs => Computed(
    ({event}: context<'state>) => ReactionTiming.remaining(event.durationMs, leadMs),
  )
  let hasActiveEffect = (world: targetWorld, identity) =>
    switch world.statusEffect(identity, None) {
    | Active(_) => true
    | _ => false
    }

  type recipient = {effect: StatusEffects.identity, name: string, durationMs: float}

  let identity = ({targetId, sourceId, effectId}: targetedEffect): StatusEffects.identity => {
    targetId,
    sourceId,
    effectId,
  }

  let recipient = (event: targetedEffect): recipient => {
    effect: identity(event),
    name: event.target,
    durationMs: event.durationMs,
  }

  let isActive = ({event, world}: context<'state>) =>
    hasActiveEffect(world, (event :> StatusEffects.identity))

  let replaceOnRefresh = (~cancelOn=?, ()): pendingTask<context<'state>> => {
    policy: ReplacePending,
    key: ({event}) => StatusEffects.keyOf((event :> StatusEffects.identity)),
    ?cancelOn,
  }

  type timing = AfterGain(float) | BeforeExpiry(float)
  let delay = timing =>
    switch timing {
    | AfterGain(ms) => Fixed(ms)
    | BeforeExpiry(ms) => beforeExpiry(ms)
    }

  let bindPersonal = (rule: effectRule<context<'state>, 'state>, ~at, ~cancelOn=?) =>
    bindEffect({
      ...rule,
      condition: isTarget,
      delayMs: delay(at),
      task: replaceOnRefresh(~cancelOn?, ()),
      guard: isActive,
    })

  let personal = (id, match, output, ~at, ~updateState=?, ~cancelOn=?) => {
    let rule = warningRule(GainsEffect, id, match, output)
    bindPersonal({...rule, ?updateState}, ~at, ~cancelOn?)
  }

  let personalDecision = (id, match, ~at, ~cancelOn=?, postRun) =>
    bindPersonal({id, eventKind: GainsEffect, match, postRun}, ~at, ~cancelOn?)

  let forPlayer = match =>
    (id, at, ~cancelOn=?, decide) => personalDecision(id, match, ~at, ~cancelOn?, decide)
}

type observedActorEvent = ActorSetPos | AddedCombatant | RemovedCombatant | CombatantMemory
type actorObservation<'context, 'state> = {
  id: string,
  eventKind: observedActorEvent,
  condition?: 'context => bool,
  updateState: 'context => 'state,
}
external observeActor: actorObservation<'context, 'state> => trigger = "%identity"

type positionEvent = ActorSetPos
type positionHandler<'context, 'state> = {
  id: string,
  eventKind: positionEvent,
  condition: 'context => bool,
  postRun: 'context => decision<'state>,
}
external bindSetPosition: positionHandler<'context, 'state> => trigger = "%identity"

type yellEvent = NpcYell
type yellMatch = {npcNameId: string, npcYellId?: abilities}
external bindYell: decisionRule<yellEvent, yellMatch, 'context, 'state> => trigger = "%identity"

type actorMove = ActorMove
type moveMatch = {moveType?: abilities}
type moveRule<'context, 'state> = {
  id: string,
  eventKind: actorMove,
  match?: moveMatch,
  condition?: 'context => bool,
  suppressMs?: interval<'context>,
  postRun?: 'context => decision<'state>,
  updateState?: 'context => 'state,
}
external bindMotion: moveRule<'context, 'state> => trigger = "%identity"

type memoryRuleEvent = CombatantMemory
type memoryMatch = {change: abilities}
type memoryObserver<'context, 'state> = {
  id: string,
  eventKind: memoryRuleEvent,
  condition: 'context => bool,
  updateState: 'context => 'state,
}
external bindMemoryObserver: memoryObserver<'context, 'state> => trigger = "%identity"
external bindMemory: optionalDecisionRule<
  memoryRuleEvent,
  memoryMatch,
  'context,
  'state,
> => trigger = "%identity"

type castExtraEvent = StartsUsingExtra | AbilityExtra
type castExtraMatch = {id: abilities}
external bindCastExtraDecision: optionalDecisionRule<
  castExtraEvent,
  castExtraMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindCastExtra: decisionRule<castExtraEvent, castExtraMatch, 'context, 'state> => trigger =
  "%identity"
external bindPositionCastExtra: positionRule<
  castExtraEvent,
  castExtraMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"

type tetherEvent = Tether
type tetherMatch = {id: abilities, source?: string, target?: string}
external bindPositionTetherDecision: optionalPositionRule<
  tetherEvent,
  tetherMatch,
  'context,
  'state,
  'capture,
> => trigger = "%identity"
external bindPositionTether: positionRule<
  tetherEvent,
  tetherMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindTetherDecision: optionalDecisionRule<
  tetherEvent,
  tetherMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindTether: decisionRule<tetherEvent, tetherMatch, 'context, 'state> => trigger =
  "%identity"

let onTether = (
  id,
  tetherId,
  output,
  ~source=?,
  ~target=?,
  ~condition=?,
  ~delayMs=?,
  ~suppressMs=?,
) => {
  // Matchers validate every present key, including keys set to undefined.
  let match: tetherMatch = {id: tetherId}
  let match = source->Option.mapOr(match, source => {...match, source})
  let match = target->Option.mapOr(match, target => {...match, target})
  bindTether(fixedWarningRule(Tether, id, match, output, ~condition?, ~delayMs?, ~suppressMs?))
}

type tetherSourceMatch = {id: abilities, @as("source") sources: abilities}
external bindTetherSourcesDecision: optionalDecisionRule<
  tetherEvent,
  tetherSourceMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindTetherSources: decisionRule<
  tetherEvent,
  tetherSourceMatch,
  'context,
  'state,
> => trigger = "%identity"

type mapEffect = MapEffect
type mapMatch = {location?: abilities, flags: abilities}
external bindMapEffect: decisionRule<mapEffect, mapMatch, 'context, 'state> => trigger = "%identity"

type nameToggle = NameToggle
type toggleMatch = {name: string, toggle: abilities}
external bindNameToggle: decisionRule<nameToggle, toggleMatch, 'context, 'state> => trigger =
  "%identity"

type markerEvent = | @as("headMarker") HeadMarker
type markerMatch = {markerId?: abilities, target?: string}
type markerObserver<'context, 'state> = {
  id: string,
  eventKind: markerEvent,
  condition?: 'context => bool,
  guard?: 'context => bool,
  delayMs?: interval<'context>,
  suppressMs?: interval<'context>,
  alert?: authoredAlert,
  response?: warningOutput,
  task?: pendingTask<'context>,
  updateState?: 'context => 'state,
  postRun?: 'context => decision<'state>,
}
external bindMarkerObserver: markerObserver<'context, 'state> => trigger = "%identity"
external bindMarker: decisionRule<markerEvent, markerMatch, 'context, 'state> => trigger =
  "%identity"

let onHeadMarker = (id, markerId, output, ~target=?, ~condition=?, ~delayMs=?, ~suppressMs=?) => {
  let match: markerMatch = {markerId: markerId}
  let match = target->Option.mapOr(match, target => {...match, target})
  bindMarker(fixedWarningRule(HeadMarker, id, match, output, ~condition?, ~delayMs?, ~suppressMs?))
}

external bindPositionMarkerDecision: optionalPositionRule<
  markerEvent,
  markerMatch,
  'context,
  'state,
  'capture,
> => trigger = "%identity"
external bindPositionMarker: positionRule<
  markerEvent,
  markerMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindMarkerDecision: optionalDecisionRule<
  markerEvent,
  markerMatch,
  'context,
  'state,
> => trigger = "%identity"

// An instance key distinguishes independent occurrences of the same mechanic.
module Instanced = {
  type ability<'event, 'context, 'state, 'result> = {
    ...logRule<abilityEvent, castMatch, 'context, 'state, 'result>,
    instance: 'event => string,
  }
  external ability: ability<'event, 'context, 'state, decision<'state>> => trigger = "%identity"
  external abilityDecision: ability<'event, 'context, 'state, option<decision<'state>>> => trigger =
    "%identity"
  type execution<'event, 'context, 'state, 'result> = {
    ...logRule<executionEvent, executionMatch, 'context, 'state, 'result>,
    instance: 'event => string,
  }
  external execution: execution<'event, 'context, 'state, decision<'state>> => trigger = "%identity"
  external executionDecision: execution<
    'event,
    'context,
    'state,
    option<decision<'state>>,
  > => trigger = "%identity"
  type effect<'event, 'context, 'state, 'result> = {
    ...logRule<effectEvent, effectMatch, 'context, 'state, 'result>,
    instance: 'event => string,
  }
  external effect: effect<'event, 'context, 'state, decision<'state>> => trigger = "%identity"
  external effectDecision: effect<'event, 'context, 'state, option<decision<'state>>> => trigger =
    "%identity"
  type marker<'event, 'context, 'state> = {
    ...logRule<markerEvent, markerMatch, 'context, 'state, option<decision<'state>>>,
    instance: 'event => string,
  }
  external markerDecision: marker<'event, 'context, 'state> => trigger = "%identity"
  type tether<'event, 'context, 'state> = {
    ...logRule<tetherEvent, tetherMatch, 'context, 'state, option<decision<'state>>>,
    instance: 'event => string,
  }
  external tetherDecision: tether<'event, 'context, 'state> => trigger = "%identity"
}

type combatantEvent = AddedCombatant
type combatantMatch = {npcNameId?: abilities, npcBaseId?: abilities}
type combatantObserver<'context, 'state> = {
  id: string,
  eventKind: combatantEvent,
  condition: 'context => bool,
  updateState: 'context => 'state,
}
external bindCombatantObserver: combatantObserver<'context, 'state> => trigger = "%identity"
external bindCombatant: decisionRule<combatantEvent, combatantMatch, 'context, 'state> => trigger =
  "%identity"
external bindCombatantDecision: optionalDecisionRule<
  combatantEvent,
  combatantMatch,
  'context,
  'state,
> => trigger = "%identity"
type combatantNameMatch = {name: string, level?: abilities}
external bindCombatantName: decisionRule<
  combatantEvent,
  combatantNameMatch,
  'context,
  'state,
> => trigger = "%identity"

type systemEvent = SystemLogMessage
type systemMatch = {id: abilities, param1?: abilities}
type systemReset = {eventKind: systemEvent, match: systemMatch}
external logSystemReset: systemReset => resetRule = "%identity"
let systemLogReset = match => logSystemReset({eventKind: SystemLogMessage, match})
external bindSystemLog: decisionRule<systemEvent, systemMatch, 'context, 'state> => trigger =
  "%identity"

type battleTalk = BattleTalk2
type talkMatch = {instanceContentTextId: abilities}
external bindBattleTalk: decisionRule<battleTalk, talkMatch, 'context, 'state> => trigger =
  "%identity"

type timelineContext<'state> = {state: option<'state>}
type cueFields = {
  eventId: abilities,
  beforeMs?: float,
  suppressMs?: float,
}
type cueOutput<'state> = {
  id: string,
  condition?: timelineContext<'state> => bool,
  alert: authoredAlert,
}
type timelineRule<'state> = {...cueFields, ...cueOutput<'state>}

type timelineEvent = | @as("timelineCue") TimelineCue
type timelineSelector = {...cueFields, kind: timelineEvent}
type timelineBinding<'state> = {...cueOutput<'state>, on: timelineSelector}
external timelineTrigger: timelineBinding<'state> => trigger = "%identity"
let bindTimelineCue = (
  {id, eventId, ?beforeMs, ?suppressMs, ?condition, alert}: timelineRule<'state>,
) =>
  timelineTrigger({id, on: {kind: TimelineCue, eventId, ?beforeMs, ?suppressMs}, ?condition, alert})

let onCastResult = (id, match, ~condition=?, postRun) =>
  bindAbility({id, eventKind: StartsUsing, match, ?condition, postRun})

type matchTable<'value> = MatchTable.table<'value>
let matchAbility = entries => MatchTable.build(AbilityId, entries)
let matchCounts = entries => MatchTable.build(Count, entries)
let matchLocations = entries => MatchTable.build(Location, entries)
let matchFlags = entries => MatchTable.build(Flags, entries)
let matchMarkers = entries => MatchTable.build(MarkerId, entries)
let matchTethers = entries => MatchTable.build(TetherId, entries)
let matchEffects = MatchTable.buildEffects

type mappedCast<'state, 'value> =
  | Collect(('state, 'value) => 'state)
  | Decide(('state, 'value) => decision<'state>)
  | DecideAfter('value => float, ('state, 'value) => decision<'state>)

type castSource<'value> = {
  match: castMatch,
  sameIdExecution: executionMatch,
  decode: string => 'value,
  on: 'state. (string, mappedCast<'state, 'value>) => trigger,
}

type castId = {abilityId: string}
type mappedCastContext<'state> = {state: 'state, event: castId}

type enemy = {
  name: string,
  cast: 'ctx 'state. (
    string,
    array<string>,
    warningOutput,
    ~condition: 'ctx => bool=?,
    ~updateState: 'ctx => 'state=?,
    ~at: castTime=?,
    ~suppressMs: float=?,
    ~cancelOn: taskCancellation=?,
  ) => trigger,
  casts: 'value. array<(string, 'value)> => castSource<'value>,
  decideCast: 'ctx 'state. (
    string,
    array<string>,
    'ctx => decision<'state>,
    ~at: castTime=?,
    ~suppressMs: float=?,
    ~cancelOn: taskCancellation=?,
  ) => trigger,
  decideExecution: 'state 'world. (
    string,
    array<string>,
    executionCheck<'state, 'world> => decision<'state>,
    ~delayMs: float=?,
    ~suppressMs: float=?,
    ~cancelOn: taskCancellation=?,
  ) => trigger,
  execute: 'state 'world. (
    string,
    array<string>,
    warning<withoutTarget>,
    ~condition: executionCheck<'state, 'world> => bool=?,
    ~delayMs: float=?,
    ~suppressMs: float=?,
  ) => trigger,
  hit: (string, array<string>, warningOutput, ~targetIndex: int=?) => trigger,
}

let scheduleDecision = (rule: decisionRule<_, _, _, _>, ~delayMs, ~suppressMs, ~cancelOn) => {
  let fixed = ms => Fixed(ms)
  {
    ...rule,
    ?delayMs,
    suppressMs: ?(suppressMs->Option.map(fixed)),
    task: ?(cancelOn->Option.map(cancelOn => {cancelOn: cancelOn})),
  }
}

let enemy = source => {
  let ids = values =>
    switch values {
    | [] => JsError.throwWithMessage("Missing ability IDs for " ++ source)
    | [id] => One(id)
    | _ => Many(values)
    }
  // StartsUsing always supplies castTimeMs, even when a callback reads only state.
  module Start = {
    external interval: interval<ReactionTiming.castContext> => interval<'ctx> = "%identity"
  }
  let timing = at => at->Option.map(time => castDelay(time)->Start.interval)
  let castMatch = (values): castMatch => {source, abilityId: ids(values)}
  let executionMatch = (values): executionMatch => {source, abilityId: ids(values)}
  let casts = (entries): castSource<_> => {
    let table = matchAbility(entries)
    let sameIdExecution = executionMatch(table.keys)
    let match = asCastMatch(sameIdExecution)
    let value = ({event}: mappedCastContext<_>) => table.require(event.abilityId)
    let on = (id, action: mappedCast<_, _>) => {
      let apply = (callback, context: mappedCastContext<_>) =>
        callback(context.state, value(context))
      switch action {
      | Collect(update) =>
        bindAbility({id, eventKind: StartsUsing, match, updateState: apply(update, _)})
      | Decide(decide) =>
        bindAbility({id, eventKind: StartsUsing, match, postRun: apply(decide, _)})
      | DecideAfter(delayMs, decide) =>
        bindAbility({
          id,
          eventKind: StartsUsing,
          match,
          delayMs: Computed(context => delayMs(value(context))),
          postRun: apply(decide, _),
        })
      }
    }
    {match, sameIdExecution, decode: table.require, on}
  }

  {
    name: source,
    casts,
    cast: (id, values, output, ~condition=?, ~updateState=?, ~at=?, ~suppressMs=?, ~cancelOn=?) => {
      let task = cancelOn->Option.map(cancelOn => {cancelOn: cancelOn})
      let rule = warningRule(
        StartsUsing,
        id,
        castMatch(values),
        output,
        ~condition?,
        ~task?,
        ~delayMs=?timing(at),
        ~suppressMs?,
      )
      bindAbility({...rule, ?updateState})
    },
    decideCast: (id, values, postRun, ~at=?, ~suppressMs=?, ~cancelOn=?) =>
      bindAbility(
        scheduleDecision(
          {id, eventKind: StartsUsing, match: castMatch(values), postRun},
          ~delayMs=timing(at),
          ~suppressMs,
          ~cancelOn,
        ),
      ),
    decideExecution: (id, values, postRun, ~delayMs=?, ~suppressMs=?, ~cancelOn=?) =>
      bindExecution(
        scheduleDecision(
          {id, eventKind: ActionExecution, match: executionMatch(values), postRun},
          ~delayMs=delayMs->Option.map(ms => Fixed(ms)),
          ~suppressMs,
          ~cancelOn,
        ),
      ),
    execute: (id, values, output, ~condition=?, ~delayMs=?, ~suppressMs=?) =>
      onActionExecution(id, executionMatch(values), output, ~condition?, ~delayMs?, ~suppressMs?),
    hit: (id, values, output, ~targetIndex=?) =>
      onActionEffect(id, {...castMatch(values), ?targetIndex}, output),
  }
}

let goLeft = (~options=?, ()) =>
  sharedResponse(Responses.responses.goLeft(options->Option.map(calloutFields)))
let goRight = (~options=?, ()) =>
  sharedResponse(Responses.responses.goRight(options->Option.map(calloutFields)))
let interrupt = () => castResponse(Responses.responses.interrupt())
let rightThenLeft = (~options=?, ()) =>
  sharedResponse(Responses.responses.rightThenLeft(options->Option.map(calloutFields)))
let leftThenRight = (~options=?, ()) =>
  sharedResponse(Responses.responses.leftThenRight(options->Option.map(calloutFields)))
let stopMoving = (~options=?, ()) =>
  sharedResponse(Responses.responses.stopMoving(options->Option.map(calloutFields)))
let stopEverything = () => sharedResponse(Responses.responses.stopEverything(None))
let sharedTankBuster = (~options=?, ()) =>
  castResponse(Responses.responses.sharedTankBuster(options->Option.map(calloutFields)))
let knockback = (~options=?, ()) =>
  sharedResponse(Responses.responses.knockback(options->Option.map(calloutFields)))
let knockbackOn = () => castResponse(Responses.responses.knockbackOn())
let moveAway = (~options=?, ()) =>
  sharedResponse(Responses.responses.moveAway(options->Option.map(calloutFields)))
let lookAwayFromSource = () => castResponse(Responses.responses.lookAwayFromSource())
let interruptOrOut = () => castResponse(Responses.responses.interruptOrOut())
let breakLineOfSight = () => castResponse(Responses.responses.breakLineOfSight())
let stun = () => castResponse(Responses.responses.stun())
let stunOrInterrupt = () => castResponse(Responses.responses.stunOrInterrupt())
let bigAoe = (~options=?, ()) =>
  sharedResponse(Responses.responses.bigAoe(options->Option.map(calloutFields)))
let awayFrom = key => castResponse(Responses.responses.awayFrom(Callouts.callout(key, None)))
