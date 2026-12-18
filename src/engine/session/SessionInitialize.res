module Frame = SessionFrame
module Task = RuleTask

type schema<'value>
type contextInput = ReplayRecording.context
type checkedContext = {logLanguage: string, options: dict<string>}
type triggerContext = {logLanguage: string, options: ContentOptions.active}
type contexts = {context: contextInput, triggerContext: Task.triggerContext}
type cueSelector = {eventId: string, kind: string}
type cueFields = {beforeMs: float, id: string, on: cueSelector}
type ruleTemplate = {
  display?: bool,
  countdownMs?: float,
  durationMs?: float,
  icon?: Task.icon,
  severity?: Task.severity,
  sound?: Task.sound,
  speechKey?: string,
}
type alertFields = {dueMs: float, instruction: option<Task.instruction>, messageKey: string}
type chatMatcher = {eventKind: string, match: dict<unknown>}

@module("./SessionCodecs.res.js") @scope("sessionSchemas")
external encounterSchema: schema<Frame.encounter> = "encounterSchema"
@module("./SessionCodecs.res.js") @scope("sessionSchemas")
external contextSchema: schema<checkedContext> = "contextSchema"
@module("./RuleMatcher.res.js") @scope("encounterLogRule")
external subscriptions: Task.matcher => array<TimelineSubscription.chatRule> = "chatSubscriptions"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
@val @scope("Object")
external finishAlert: (alertFields, dict<unknown>) => Frame.alert = "assign"
@val @scope("JSON") external json: 'data => string = "stringify"
@send external parse: (schema<'value>, 'input) => 'value = "parse"
external triggerContext: triggerContext => Task.triggerContext = "%identity"
external sessionContext: checkedContext => contextInput = "%identity"
external structuredFrame: TimelineState.frame => SessionTimelineCues.frame = "%identity"
external timelineDocument: TimelinePlan.timeline => TimelineScopes.document = "%identity"
external matcherFields: Task.matcher => chatMatcher = "%identity"
external cueInput: cueFields => unknown = "%identity"
external property: 'value => unknown = "%identity"

let contexts = (input, encounter: Frame.encounter): contexts => {
  let context = parse(contextSchema, input)
  let options = freeze(context.options)
  let trigger = triggerContext(
    freeze({
      logLanguage: context.logLanguage,
      options: ContentOptions.resolveContentOptions(
        encounter.id,
        encounter.contentSettings,
        options,
      ),
    }),
  )
  {context: freeze(sessionContext({...context, options})), triggerContext: trigger}
}

let cancellationFor = (rule: Task.definition) => rule.task->Option.flatMap(task => task.cancelOn)
let cancellationMatcher = (rule: Task.definition) =>
  cancellationFor(rule)->Option.flatMap(cancellation => cancellation.on)

let chat = (encounter: Frame.encounter, externalRules) =>
  externalRules->Array.concat(
    encounter.encounterLogRules->Array.flatMap(rule =>
      subscriptions(rule.on)->Array.concat(
        cancellationMatcher(rule)->Option.mapOr([], subscriptions),
      )
    ),
  )

let structured = (encounter: Frame.encounter): option<SessionStructuredTimeline.state> => {
  let rules = encounter.encounterLogRules
  if (
    encounter.initialState->Option.isNone &&
      rules->Array.some(rule => rule.updateState->Option.isSome)
  ) {
    JsError.throwWithMessage("Shared state updates require an initialState factory")
  }
  switch encounter.timeline {
  | None =>
    if (
      encounter.timelineTriggers->Array.length > 0 ||
        rules->Array.some(rule => rule.scope == "phase" || rule.phases->Option.isSome)
    ) {
      JsError.throwWithMessage("Phase rules and timeline cues require KDL")
    }
    None
  | Some(timeline) =>
    let document = TimelineDocument.read(TimelineDocument.sourceValue(timeline))
    let profile = TimelineInput.inspect(document)
    if profile.diagnostics->Array.length > 0 {
      JsError.throwWithMessage(
        "Unsupported structured timeline inputs: " ++ json(profile.diagnostics),
      )
    }
    let phases =
      timelineDocument(document)->TimelineScopes.phases->Array.map(phase => phase.id)->Set.fromArray
    rules->Array.forEach(rule => {
      let unknown =
        rule.phases->Option.mapOr(false, declared =>
          declared->Array.some(id => !(phases->Set.has(id)))
        )
      if unknown {
        JsError.throwWithMessage("Unknown trigger phase in " ++ rule.id)
      }
    })
    let bindings = encounter.timelineTriggers->Array.mapWithIndex((trigger, index) =>
      cueInput({
        beforeMs: trigger.beforeMs,
        id: Int.toString(index),
        on: {eventId: trigger.entryId, kind: "timelineCue"},
      })
    )
    Some({
      signalKinds: profile.signalKinds,
      abilityExecutionFilter: profile.abilityExecutionFilter,
      chatRules: chat(encounter, profile.chatRules),
      frame: TimelineRuntime.create(document, Some(bindings), None)->structuredFrame,
      waits: [],
      cueLastAt: None,
    })
  }
}

let cancellationTriggers = (encounter: Frame.encounter) => {
  let rules = encounter.encounterLogRules
  let ids = rules->Array.map(rule => rule.groupId->Option.getOr(rule.id))->Set.fromArray
  let triggers = Set.make()
  rules->Array.forEach(rule =>
    cancellationFor(rule)
    ->Option.flatMap(cancellation => cancellation.triggerId)
    ->Option.forEach(targets =>
      targets->Array.forEach(
        id => {
          if !(ids->Set.has(id)) {
            JsError.throwWithMessage("Unknown cancellation trigger " ++ id ++ " in " ++ rule.id)
          }
          triggers->Set.add(id)
        },
      )
    )
  )
  triggers
}

let executionAbilityIds = (encounter: Frame.encounter) => {
  let resets = encounter.resetOn->Array.filter(rule => rule.combatTransition->Option.isNone)
  let rules = encounter.encounterLogRules->Array.flatMap(rule =>
    switch cancellationMatcher(rule) {
    | Some(cancellation) => [rule.on, cancellation]
    | None => [rule.on]
    }
  )
  let matchers =
    resets
    ->Array.concat(rules)
    ->Array.map(matcherFields)
    ->Array.filter(matcher => matcher.eventKind == "ActionExecution")
  let abilities = Set.make()
  let restricted = matchers->Array.every(matcher => {
    let requested = matcher.match->Dict.get("abilityId")->TriggerMatch.alternatives
    requested->Array.every(value =>
      switch value->Option.flatMap(TriggerMatch.scalarString) {
      | Some(id) =>
        abilities->Set.add(HexFields.hexKey(id))
        true
      | None => false
      }
    )
  })
  restricted ? Some(abilities) : None
}

let defaultContext: contextInput = {logLanguage: "unknown"}
let create = (input, inputContext): Frame.t => {
  let encounter = parse(encounterSchema, input)
  let structured = structured(encounter)
  let prepared = contexts(inputContext->Option.getOr(defaultContext), encounter)
  {
    alerts: [],
    alertChanges: [],
    outputOwners: Map.make(),
    cleared: false,
    contentFailures: [],
    ruleTrace: [],
    context: prepared.context,
    triggerContext: prepared.triggerContext,
    elapsedMs: 0.0,
    sharedState: Some(freeze(Dict.make())),
    mechanicOwner: None,
    rounds: MechanicRounds.create(encounter.mechanicRounds),
    cancellationTriggers: cancellationTriggers(encounter),
    positionRequests: [],
    logRuleTasks: [],
    logRuleState: Map.make(),
    encounter,
    initialZonePending: true,
    rootActorId: None,
    defeatedActorId: None,
    encounterReset: None,
    invocationOffset: 0.0,
    inputKind: None,
    job: None,
    logEvent: None,
    actionObservation: None,
    actionExecutions: Map.make(),
    executionAbilityIds: executionAbilityIds(encounter),
    // A new session has no receipt from a previous source.
    messages: freeze([]),
    pending: [],
    playerId: None,
    playerName: None,
    record: None,
    role: None,
    sequence: None,
    sourceChange: None,
    structured,
    world: WorldState.empty,
    positionSequenceFloor: 0.0,
    zoneId: None,
  }
}

let checkDeadline = (dueMs, delay, failure) =>
  delay->Option.forEach(delay => {
    if RuleSchedule.deadline(dueMs, delay)->Option.isNone {
      JsError.RangeError.throwWithMessage(failure)
    }
  })

let createAlert = (dueMs, messageKey, template: ruleTemplate, instruction) => {
  checkDeadline(dueMs, template.durationMs, "Alert expiration is outside the safe integer range")
  checkDeadline(
    dueMs,
    template.countdownMs,
    "Alert countdown deadline is outside the safe integer range",
  )
  let fields = Dict.make()
  let set = (name, value) => value->Option.forEach(value => fields->Dict.set(name, value))

  // Display has a default. Retain the field only when an author explicitly hides the alert.
  if template.display == Some(false) {
    fields->Dict.set("display", property(false))
  }
  set("icon", template.icon->Option.map(property))
  set("countdownMs", template.countdownMs->Option.map(property))
  set("durationMs", template.durationMs->Option.map(property))
  set("severity", template.severity->Option.map(property))
  set("sound", template.sound->Option.map(property))
  set("speechKey", template.speechKey->Option.map(property))
  finishAlert({dueMs, instruction, messageKey}, fields)
}

type api = {
  create: (unknown, option<contextInput>) => Frame.t,
  createContexts: (contextInput, Frame.encounter) => contexts,
  createAlert: (float, string, ruleTemplate, option<Task.instruction>) => Frame.alert,
}
let sessionState: api = {create, createAlert, createContexts: contexts}
