// The engine binds these definitions to the same validated catalogs and timeline plans.
type factory = EncounterCompiler.factory
type trigger
type castOutput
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
type castMatch = {
  abilityId: abilities,
  source?: string,
  target?: string,
  targetIndex?: int,
  phase?: string,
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
type severity = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm
type calloutOptions = {
  id?: string,
  severity?: severity,
  speechKey?: string,
  durationMs?: float,
  expiresAtMs?: float,
  countdownMs?: float,
  values?: dict<string>,
}
type castOptions<'context> = {condition: 'context => bool}

external compilerInput: definition<'state> => EncounterCompiler.definition = "%identity"
let define = definition => EncounterCompiler.create(compilerInput(definition))
@module("./CastAuthoring.res.js")
external onCast: (string, castMatch, castOutput, ~options: castOptions<'context>=?) => trigger =
  "onCast"
let castFrom = source => (id, abilityId, output) => onCast(id, {source, abilityId}, output)
@module("./Callouts.res.js")
external authoredAlert: (string, ~options: calloutOptions=?) => authoredAlert = "callout"
@module("./Responses.res.js") external tankCleaveCue: unit => authoredAlert = "tankCleaveCue"
external castAlert: authoredAlert => castOutput = "%identity"

let callout = (key, ~options=?) => castAlert(authoredAlert(key, ~options?))

type silent = {speechKey: option<string>}
@val @scope("Object") external withSpeech: (authoredAlert, silent) => authoredAlert = "assign"

let silentAlert = (key, options) => withSpeech(authoredAlert(key, ~options), {speechKey: None})

@unboxed
type messageValue = Text(string) | Numeric(float)
type messageValues = {values: dict<messageValue>}
@val @scope("Object")
external assignValues: (dict<unit>, authoredAlert, messageValues) => authoredAlert = "assign"
let withValues = (alert, values) => assignValues(Dict.make(), alert, {values: values})

@module("./Responses.res.js") @scope("responses")
external aoe: (~options: calloutOptions=?, unit) => castOutput = "aoe"
@module("./Responses.res.js") @scope("responses")
external spread: (~options: calloutOptions=?, unit) => castOutput = "spread"
@module("./Responses.res.js") @scope("responses")
external tankBuster: calloutOptions => castOutput = "tankBuster"

type swapOptions = {swapWithoutTarget?: bool}
@module("./Responses.res.js") @scope("responses")
external tankBusterSwap: (~options: swapOptions=?, unit) => castOutput = "tankBusterSwap"
@module("./Responses.res.js") @scope("responses")
external stack: (~options: calloutOptions=?, unit) => castOutput = "stack"
@module("./Responses.res.js") @scope("responses")
external tankCleave: (~options: calloutOptions=?, unit) => castOutput = "tankCleave"
@module("./Responses.res.js") @scope("responses")
external getBehind: (~options: calloutOptions=?, unit) => castOutput = "getBehind"

let timeline = (~id, ~zoneId) => define({id, zoneId: Zone(zoneId)})

let casts = (~id, ~zoneId, triggers) => define({id, zoneId: Zone(zoneId), triggers})

type abilityEvent = | @as("StartsUsing") StartsUsing | @as("ActionEffect") ActionEffect
type executionEvent = ActionExecution
type actionFields = {eventKind: abilityEvent, mutable suppressMs?: float, mutable delayMs?: float}

@val @scope("Object")
external withActionFields: (dict<unit>, trigger, actionFields) => trigger = "assign"

let onActionEffect = (id, match, output, ~options=?, ~suppressMs=?, ~delayMs=?) => {
  // Both event kinds match abilities and choose between alerts and responses the same way.
  let trigger = onCast(id, match, output, ~options?)
  let fields: actionFields = {eventKind: ActionEffect}
  suppressMs->Option.forEach(value => fields.suppressMs = Some(value))
  delayMs->Option.forEach(value => fields.delayMs = Some(value))
  withActionFields(Dict.make(), trigger, fields)
}

type effectEvent = | @as("GainsEffect") GainsEffect | @as("LosesEffect") LosesEffect
type effectMatch = {effectId: abilities, source?: string, target?: string}
type diagnostic =
  | @as("insufficientEvidence") InsufficientEvidence
  | @as("position.invalidActor") InvalidPositionActor
  | @as("position.actorChanged") PositionActorChanged
  | @as("position.unobserved") PositionUnobserved
  | @as("position.invalidated") PositionInvalidated
  | @as("position.stale") PositionStale
  | @as("position.beforeWindow") PositionBeforeWindow
  | @as("position.heading") PositionHeadingMissing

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
type response<'context, 'state> = {evaluate: 'context => decision<'state>}
external asResponse: response<'context, 'state> => castOutput = "%identity"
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
  response?: castOutput,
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
type effectRule<'context, 'state> = decisionRule<effectEvent, effectMatch, 'context, 'state>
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

let onGainsEffect = (id, match, ~condition, ~delayMs=?, alert) =>
  bindEffect({id, eventKind: GainsEffect, match, condition, ?delayMs, alert})

type abilityRule<'context, 'state> = decisionRule<abilityEvent, castMatch, 'context, 'state>
external bindAbility: abilityRule<'context, 'state> => trigger = "%identity"
type instancedAbility<'event, 'context, 'state> = {
  ...logRule<abilityEvent, castMatch, 'context, 'state, decision<'state>>,
  instance: 'event => string,
}
external bindInstancedAbility: instancedAbility<'event, 'context, 'state> => trigger = "%identity"
external bindAbilityDecision: logRule<
  abilityEvent,
  castMatch,
  'context,
  'state,
  option<decision<'state>>,
> => trigger = "%identity"
module CastActionGroup = {
  type sharedMatch = {abilityId?: abilities, source?: string, phase?: string}
  type handler<'context, 'state> = {
    match?: castMatch,
    updateState: 'context => 'state,
  }
  type events<'context, 'state> = {
    @as("StartsUsing") cast: handler<'context, 'state>,
    @as("ActionEffect") effect: handler<'context, 'state>,
  }
  type rule<'context, 'state> = {
    id: string,
    eventGroup: string,
    match: sharedMatch,
    suppressMs?: interval<'context>,
    events: events<'context, 'state>,
  }
  external bind: rule<'context, 'state> => trigger = "%identity"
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
external bindExtraControlDecision: logRule<
  extraControl,
  extraControlMatch,
  'context,
  'state,
  option<decision<'state>>,
> => trigger = "%identity"
external bindExecution: decisionRule<executionEvent, castMatch, 'context, 'state> => trigger =
  "%identity"
type abilitySourceMatch = {abilityId: abilities, @as("source") sources: abilities}
external bindAbilitySources: decisionRule<
  abilityEvent,
  abilitySourceMatch,
  'context,
  'state,
> => trigger = "%identity"
external bindAbilitySourcesDecision: logRule<
  abilityEvent,
  abilitySourceMatch,
  'context,
  'state,
  option<decision<'state>>,
> => trigger = "%identity"

type captured<'value> = {capture: 'value}
type capturedDecision<'context, 'value, 'state> = {
  capture: 'context => 'value,
  postRun: captured<'value> => decision<'state>,
}
@val @scope("Object")
external addCapture: (
  dict<unit>,
  abilityRule<'context, 'state>,
  capturedDecision<'context, 'value, 'state>,
) => trigger = "assign"
let bindCapturedAbility = (rule, decision) => addCapture(Dict.make(), rule, decision)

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
type positionCast<'context, 'state, 'capture> = positionRule<
  abilityEvent,
  castMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
>
external bindPositionCast: positionCast<'context, 'state, 'capture> => trigger = "%identity"
external bindPositionExecution: positionRule<
  executionEvent,
  castMatch,
  'context,
  'state,
  decision<'state>,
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

type targetWorld
type targetEvent = {targetId: string}
type targetContext = {event: targetEvent, world: targetWorld}
@module("./Responses.res.js") external isTarget: targetContext => bool = "isYou"

type targetRelation = | @as("self") Self | @as("other") Other | @as("unknown") Unknown
type classifiedTarget = {relation: targetRelation, name: option<string>}
@module("./Responses.res.js")
external classifyTarget: targetContext => classifiedTarget = "classifyTarget"

type cleansePlayer = {hasCapability: string => bool}
type cleanseWorld = {player: cleansePlayer}
type cleanseEvent = {target: string}
type cleanseContext = {event: cleanseEvent, world: cleanseWorld}
let canCleanse = ({world}: cleanseContext) => world.player.hasCapability("cleanse")
let cleanseTarget = ({event}: cleanseContext) => dict{"player": event.target}

type targetedEffect = {targetId: string, durationMs: float}
type targetedEffectContext = {event: targetedEffect, world: targetWorld}
@module("./Responses.res.js") external isEffectTarget: targetedEffectContext => bool = "isYou"
let effectLeadTime = (leadMs, {event}: targetedEffectContext) =>
  ReactionTiming.remaining(event.durationMs, leadMs)

type observedActorEvent = ActorSetPos | AddedCombatant | RemovedCombatant | CombatantMemory
type actorObservation<'context, 'state> = {
  id: string,
  eventKind: observedActorEvent,
  condition?: 'context => bool,
  updateState: 'context => 'state,
}
external observeActor: actorObservation<'context, 'state> => trigger = "%identity"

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
external bindMemory: logRule<
  memoryRuleEvent,
  memoryMatch,
  'context,
  'state,
  option<decision<'state>>,
> => trigger = "%identity"

type castExtraEvent = StartsUsingExtra | AbilityExtra
type castExtraMatch = {id: abilities}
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
external bindPositionTether: positionRule<
  tetherEvent,
  tetherMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindTether: decisionRule<tetherEvent, tetherMatch, 'context, 'state> => trigger =
  "%identity"
type tetherSourceMatch = {id: abilities, @as("source") sources: abilities}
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
  response?: castOutput,
  task?: pendingTask<'context>,
  updateState?: 'context => 'state,
  postRun?: 'context => decision<'state>,
}
external bindMarkerObserver: markerObserver<'context, 'state> => trigger = "%identity"
external bindMarker: decisionRule<markerEvent, markerMatch, 'context, 'state> => trigger =
  "%identity"
external bindPositionMarker: positionRule<
  markerEvent,
  markerMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindMarkerDecision: logRule<
  markerEvent,
  markerMatch,
  'context,
  'state,
  option<decision<'state>>,
> => trigger = "%identity"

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
external bindCombatantDecision: logRule<
  combatantEvent,
  combatantMatch,
  'context,
  'state,
  option<decision<'state>>,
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
external bindSystemLog: decisionRule<systemEvent, systemMatch, 'context, 'state> => trigger =
  "%identity"

type battleTalk = BattleTalk2
type talkMatch = {instanceContentTextId: abilities}
external bindBattleTalk: decisionRule<battleTalk, talkMatch, 'context, 'state> => trigger =
  "%identity"

type timelineEvent = | @as("timelineCue") TimelineCue
type timelineSelector = {
  kind: timelineEvent,
  eventId: abilities,
  beforeMs?: float,
  suppressMs?: float,
}
type timelineContext<'state> = {state: option<'state>}
type timelineRule<'state> = {
  id: string,
  on: timelineSelector,
  condition?: timelineContext<'state> => bool,
  alert: authoredAlert,
}
external bindTimelineCue: timelineRule<'state> => trigger = "%identity"

let onCastResult = (id, match, ~condition, postRun) =>
  bindAbility({id, eventKind: StartsUsing, match, condition, postRun})

type matchTable<'value> = MatchTable.table<'value>
let matchAbility = entries => MatchTable.build(AbilityId, entries)
let matchCounts = entries => MatchTable.build(Count, entries)
let matchLocations = entries => MatchTable.build(Location, entries)
let matchFlags = entries => MatchTable.build(Flags, entries)
let matchMarkers = entries => MatchTable.build(MarkerId, entries)
let matchEffects = MatchTable.buildEffects

@module("./Responses.res.js") @scope("responses")
external goLeft: (~options: calloutOptions=?, unit) => castOutput = "goLeft"
@module("./Responses.res.js") @scope("responses")
external goRight: (~options: calloutOptions=?, unit) => castOutput = "goRight"
@module("./Responses.res.js") @scope("responses")
external interrupt: unit => castOutput = "interrupt"
@module("./Responses.res.js") @scope("responses")
external rightThenLeft: calloutOptions => castOutput = "rightThenLeft"
@module("./Responses.res.js") @scope("responses")
external leftThenRight: calloutOptions => castOutput = "leftThenRight"
@module("./Responses.res.js") @scope("responses")
external stopMoving: (~options: calloutOptions=?, unit) => castOutput = "stopMoving"
@module("./Responses.res.js") @scope("responses")
external stopEverything: unit => castOutput = "stopEverything"
@module("./Responses.res.js") @scope("responses")
external sharedTankBuster: (~options: calloutOptions=?, unit) => castOutput = "sharedTankBuster"
@module("./Responses.res.js") @scope("responses")
external knockback: (~options: calloutOptions=?, unit) => castOutput = "knockback"
@module("./Responses.res.js") @scope("responses")
external knockbackOn: unit => castOutput = "knockbackOn"
@module("./Responses.res.js") @scope("responses")
external moveAway: (~options: calloutOptions=?, unit) => castOutput = "moveAway"
@module("./Responses.res.js") @scope("responses")
external lookAwayFromSource: unit => castOutput = "lookAwayFromSource"
@module("./Responses.res.js") @scope("responses")
external interruptOrOut: unit => castOutput = "interruptOrOut"
@module("./Responses.res.js") @scope("responses")
external breakLineOfSight: unit => castOutput = "breakLineOfSight"
@module("./Responses.res.js") @scope("responses") external stun: unit => castOutput = "stun"
@module("./Responses.res.js") @scope("responses")
external stunOrInterrupt: unit => castOutput = "stunOrInterrupt"
@module("./Responses.res.js") @scope("responses")
external bigAoe: (~options: calloutOptions=?, unit) => castOutput = "bigAoe"
@module("./Responses.res.js") @scope("responses")
external awayFrom: authoredAlert => castOutput = "awayFrom"
