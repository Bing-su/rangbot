open ZodSchema

type raw = unknown
type authored
type issue = {code: string, path: array<string>, message: string}
type refinement = {path: array<string>, message: string}
type issues
type alertOutput = {display?: bool, speechKey?: string, sound?: raw}
type waitTiming = {waitMs?: float, elapsedValueKey?: string}
@unboxed type triggerNames = Single(string) | Several(array<string>)
type cancellationInput = {triggerId: triggerNames}
type cancellationOutput = {triggerId: array<string>}
type ruleCheck = {
  watch?: raw,
  request?: raw,
  resolve?: raw,
  outputId?: raw,
  alert?: raw,
  scope: string,
  updateState?: raw,
}
type encounterContext = {logLanguage: string, options: dict<string>}
type encounter = SessionFrame.encounter
type decision = RuleTask.decision
type resolvedAlert = {
  messageKey: string,
  values?: RuleTask.values,
  instruction?: RuleTask.instruction,
}
type routes = {id: string, encounter: raw, zoneIds?: array<string>}
type roundContracts = {
  encounterLogRules: array<RuleTask.definition>,
  mechanicRounds: array<MechanicRounds.definition>,
}
type codecs = {
  conditionResult: t<bool>,
  taskCancellationSchema: t<option<RuleTask.cancellation>>,
  taskPolicySchema: t<string>,
  combatResetSchema: t<raw>,
  contextSchema: t<encounterContext>,
  encounterSchema: t<encounter>,
  inputSchema: t<OrderedInputCodec.session>,
  postRunSchema: t<decision>,
  resolvedAlertSchema: t<resolvedAlert>,
  severitySchema: t<RuleTask.severity>,
  soundSchema: t<string>,
  valuesSchema: t<RuleTask.values>,
  stateSchema: t<RuleTask.state>,
  timelineEntryId: t<string>,
  zoneIdentifier: t<string>,
}

@module("zod") @scope("z") external callable: unit => t<raw> = "function"
@module("zod") @scope("z") external custom: (raw => bool) => t<authored> = "custom"
@module("zod") @scope("z") external json: unit => t<raw> = "json"
@module("zod") @scope("z") external absent: unit => t<option<raw>> = "undefined"
let icon: t<raw> = variant(CombatIcon.iconSchema)
let instruction: t<raw> = variant(Instruction.instructionSchema)
let contentSettings: t<raw> = variant(ContentOptionSchema.contentSettingsSchema)
let matcher: t<raw> = variant(RuleMatcher.matcherSchema)
@send external trim: t<string> => t<string> = "trim"
@send external refineAt: (t<'value>, 'value => bool, refinement) => t<'value> = "refine"
@send external check: (t<'value>, ('value, issues) => unit) => t<'value> = "superRefine"
@send external addIssue: (issues, issue) => unit = "addIssue"
@val @scope("Object") external withFields: (dict<raw>, 'base, 'extra) => 'fields = "assign"
external outputFields: 'value => alertOutput = "%identity"
external waitTiming: raw => waitTiming = "%identity"
external roundContracts: encounter => roundContracts = "%identity"

let callable = callable()
let authored = custom(value => safeParse(callable, value).data->Option.isSome)
let nonempty = text()->minText(1)
let trimmed = text()->trim->minText(1)
let milliseconds = finiteNumber()->integral->nonnegativeFloat
let positiveMs = milliseconds->positive
let identifier = text()->matchText(/^[0-9a-f]+$/i)->transform(String.toUpperCase)
let zoneIdentifier = identifier->transform(HexFields.hexKey)
let severity = enumeration([RuleTask.Info, RuleTask.Alert, RuleTask.Alarm])
let sound = enumeration(["powerUp"])
let values: t<RuleTask.values> = record(
  nonempty,
  union([variant(text()), variant(finiteNumber()->finite)]),
)
let memory = json()
let state = record(nonempty, json())
let logLanguage = nonempty->limitText(32)
let contextSchema: t<encounterContext> = strict({
  "logLanguage": logLanguage,
  "options": TriggerOptions.triggerOptions->default(Dict.make()),
})

let hasOutput = value => {
  let alert = outputFields(value)
  alert.display != Some(false) || Option.isSome(alert.speechKey) || Option.isSome(alert.sound)
}
let visibleAlert = {
  "icon": icon->optional,
  "messageKey": nonempty,
  "severity": severity->optional,
  "sound": sound->optional,
  "speechKey": nonempty->optional,
  "countdownMs": positiveMs->optional,
  "display": boolean()->optional,
  "durationMs": positiveMs->optional,
}
let validateOutput = schema =>
  schema->refineMessage(hasOutput, "An invisible trigger must request audio")

let decisionAlert: t<RuleTask.decisionAlert> =
  strict(
    withFields(
      Dict.make(),
      visibleAlert,
      {
        "expiresAtMs": milliseconds->optional,
        "id": nonempty->optional,
        "instruction": instruction->optional,
        "values": values->optional,
      },
    ),
  )
  ->validateOutput
  ->refineMessage((alert: RuleTask.decisionAlert) => {
    Option.isNone(alert.expiresAtMs) || Option.isNone(alert.durationMs)
  }, "Choose durationMs or expiresAtMs, not both")
let authoredAlert: t<raw> =
  strict(
    withFields(Dict.make(), visibleAlert, {"instruction": instruction->optional}),
  )->validateOutput

let timer: t<RuleTask.timer> = strict({
  "action": enumeration([RuleTask.After, RuleTask.Keep, RuleTask.Replace, RuleTask.Cancel]),
  "delayMs": milliseconds,
  "capture": strict({"message": json()}),
})->refineMessage(
  (timer: RuleTask.timer) => timer.action == Cancel ? timer.delayMs == 0.0 : timer.delayMs > 0.0,
  "Only cancellation has zero delay",
)
let decisionWith = local =>
  strict({
    "timers": timer->array->readonly->optional,
    "localState": local->optional,
    "state": state->optional,
    "retract": nonempty->array->readonly->optional,
    "cancelTasks": union([variant(literal(true)), variant(nonempty->array->readonly)])->optional,
    "alerts": decisionAlert->array->readonly->optional,
    "diagnostic": nonempty->optional,
  })
let postRunSchema: t<decision> = decisionWith(state)
type completionFields = {alerts: bool}
@send external omitAlerts: (t<decision>, completionFields) => t<decision> = "omit"
type contract = {runtime: RuleTask.localContract, completion: t<decision>}
let contract = (~groupFactory, read, decision): contract => {
  runtime: {groupFactory, read, finish: input => safeParse(decision, input).data},
  completion: omitAlerts(decision, {alerts: true}),
}
external asValue: RuleTask.state => raw = "%identity"
@val external undefinedLocal: raw = "undefined"
let recordLocal = contract(
  ~groupFactory=false,
  input => safeParse(state, input).data->Option.map(asValue),
  postRunSchema,
)
// A successful None has no JSON payload. The outer option records validation success.
let valueLocal = contract(
  ~groupFactory=true,
  input => input === undefinedLocal ? Some(input) : safeParse(memory, input).data,
  decisionWith(memory),
)
@module("zod") @scope("z")
external known: (RuleTask.localContract => bool) => t<RuleTask.localContract> = "custom"
@send external fallback: (t<'a>, unit => 'a) => t<'a> = "default"
let localContract =
  known(c => c === recordLocal.runtime || c === valueLocal.runtime)->fallback(() =>
    recordLocal.runtime
  )
let resolvedAlert: t<resolvedAlert> = strict({
  "instruction": instruction->optional,
  "messageKey": nonempty,
  "values": values->optional,
})
let suppression: t<raw> = strict({"group": nonempty, "durationMs": milliseconds})
let timelineTrigger: t<raw> =
  strict(
    withFields(
      Dict.make(),
      visibleAlert,
      {
        "beforeMs": milliseconds,
        "condition": authored->optional,
        "delayMs": milliseconds->optional,
        "elapsedValueKey": nonempty->optional,
        "entryId": nonempty,
        "outputId": nonempty->optional,
        "order": milliseconds->optional,
        "resolveParameters": text()->array->optional,
        "suppression": suppression->optional,
        "resolve": authored->optional,
        "waitMs": positiveMs->optional,
      },
    ),
  )
  ->validateOutput
  ->refineMessage(trigger => {
    let timing = waitTiming(trigger)
    Option.isSome(timing.waitMs) == Option.isSome(timing.elapsedValueKey)
  }, "A measured wait requires both waitMs and elapsedValueKey")

let cancellationInput: t<cancellationInput> = strict({
  "triggerId": union([variant(trimmed), variant(trimmed->array->minItems(1))]),
})
let cancellationIds = cancellationInput->transform(({triggerId}): cancellationOutput => {
  triggerId: switch triggerId {
  | Single(id) => [id]
  | Several(ids) => ids
  },
})
let matchCancellation: t<raw> = strict({"on": matcher, "matches": authored})
let cancelOn: t<option<RuleTask.cancellation>> =
  union([variant(cancellationIds), variant(matchCancellation)])->optional
let taskPolicy = enumeration(["keepPending", "replacePending"])
let queuedTask: t<raw> = strict({
  "cancelOn": cancelOn,
  "key": authored->optional,
  "policy": taskPolicy->optional,
  "oncePerRound": absent()->optional,
})
let roundTask: t<raw> = strict({
  "cancelOn": cancelOn,
  "key": authored,
  "oncePerRound": literal(true),
  "policy": absent()->optional,
})
let task = union([queuedTask, roundTask])->optional
let watch: t<raw> = strict({
  "intervalMs": milliseconds->minFloat(100.0),
  "timeoutMs": positiveMs,
  "until": authored,
  "onExpire": authored->optional,
})
let duration: t<raw> = union([variant(milliseconds), variant(authored)])

let ruleBase: t<raw> = strict({
  "order": milliseconds->optional,
  "id": trimmed,
  "on": matcher,
  "phases": nonempty->array->minItems(1)->optional,
  "groupCondition": authored->optional,
  "policyId": trimmed->optional,
  "localContract": localContract,
  "initialLocalState": authored->optional,
  "condition": authored->optional,
  "scope": enumeration(["encounter", "phase", "territory"])->default("encounter"),
})
let reaction: t<RuleTask.definition> = {
  let schema: t<ruleCheck> = ruleBase->extend({
    "groupId": nonempty->optional,
    "updateState": authored->optional,
    "capture": authored->optional,
    "delayMs": duration->optional,
    "request": authored->optional,
    "watch": watch->optional,
    "guard": authored->optional,
    "instance": authored->optional,
    "task": task,
    "preRun": authored->optional,
    "outputId": authored->optional,
    "postRun": authored->optional,
    "resolve": authored->optional,
    "alert": authoredAlert->optional,
    "resolveParameters": text()->array->optional,
    "suppressMs": duration->optional,
  })
  schema
  ->refineAt(
    rule => Option.isNone(rule.watch) || Option.isSome(rule.request),
    {
      message: "A combatant watch requires a query request",
      path: ["watch"],
    },
  )
  ->refineAt(
    rule =>
      (Option.isNone(rule.resolve) && Option.isNone(rule.outputId)) || Option.isSome(rule.alert),
    {
      message: "An encounter log resolver or output ID requires an alert",
      path: ["resolve"],
    },
  )
  ->refineAt(
    rule => rule.scope != "territory" || Option.isNone(rule.updateState),
    {
      message: "Territory rules cannot update encounter state",
      path: ["scope"],
    },
  )
  ->variant
}
let collector: t<RuleTask.definition> = ruleBase->extend({
  "groupId": nonempty,
  "collect": authored,
  "task": absent()->optional,
  "suppressMs": absent()->optional,
  "resolveParameters": absent()->optional,
})
let delivery: t<RuleTask.definition> = ruleBase->extend({
  "groupId": nonempty,
  "route": authored,
  "postRun": authored,
  "task": absent()->optional,
  "suppressMs": duration->optional,
  "resolveParameters": absent()->optional,
})
let rule = union([reaction, collector, delivery])
let combatReset: t<raw> = strict({"combatTransition": enumeration(["entered", "left", "changed"])})
let roundGroup: t<MechanicRounds.definition> = strict({
  "groupId": trimmed,
  "startOn": trimmed->array->minItems(1),
  "endOn": trimmed->array->default([]),
})

let checkRuleOwnership = (encounter, issues) => {
  let {encounterLogRules, mechanicRounds} = roundContracts(encounter)
  let emit = (field, message) => addIssue(issues, {code: "custom", path: [field], message})
  let groups = Set.make()
  let owners = Map.make()
  let encounterRules = Set.make()
  encounterLogRules->Array.forEach((rule: RuleTask.definition) => {
    let id = RuleTask.triggerId(rule)
    let owner = RuleTask.stateOwner(rule)
    if rule.policyId->Option.isSome && rule.groupId->Option.isNone {
      emit("encounterLogRules", "Named policies require a group: " ++ rule.id)
    }
    switch owners->Map.get(id) {
    | Some(previous) if previous != owner =>
      emit("encounterLogRules", "Ambiguous trigger ID: " ++ id)
    | _ => owners->Map.set(id, owner)
    }
    if rule.scope == "encounter" {
      encounterRules->Set.add(id)->ignore
    }
  })
  mechanicRounds->Array.forEach((group: MechanicRounds.definition) => {
    let handlers =
      encounterLogRules->Array.filter((rule: RuleTask.definition) =>
        rule.groupId == Some(group.groupId)
      )
    if (
      groups->Set.has(group.groupId) ||
      handlers->Array.length == 0 ||
      handlers->Array.some((rule: RuleTask.definition) => rule.scope != "encounter")
    ) {
      emit("mechanicRounds", "Invalid encounter round group: " ++ group.groupId)
    }
    let boundaries = group.startOn->Array.concat(group.endOn)
    if (
      boundaries->Set.fromArray->Set.size != boundaries->Array.length ||
        boundaries->Array.some(id =>
          owners->Map.get(id) == Some(group.groupId) || !(encounterRules->Set.has(id))
        )
    ) {
      emit(
        "mechanicRounds",
        "Round boundaries must name distinct encounter triggers outside " ++ group.groupId,
      )
    }
    groups->Set.add(group.groupId)->ignore
  })
  encounterLogRules->Array.forEach((rule: RuleTask.definition) => {
    let isRoundTask = rule.task->Option.flatMap(task => task.oncePerRound) == Some(true)
    let validGroup = rule.groupId->Option.mapOr(false, id => groups->Set.has(id))
    if isRoundTask && !validGroup {
      emit("encounterLogRules", "Once-per-round task requires a round group: " ++ rule.id)
    }
  })
}
let encounterSchema: t<encounter> = strict({
  "id": nonempty->default("encounter"),
  "contentSettings": contentSettings->optional,
  "encounterLogRules": rule
  ->array
  ->refineMessage(
    rules =>
      rules->Array.map((rule: RuleTask.definition) => rule.id)->Set.fromArray->Set.size ==
        rules->Array.length,
    "Encounter log rule IDs must be unique",
  )
  ->default([]),
  "mechanicRounds": roundGroup->array->default([]),
  "initialState": authored->optional,
  "rootActor": authored->optional,
  "resetOn": union([matcher, combatReset])->array->default([]),
  "timeline": union([variant(nonempty), variant(custom(TimelineDocument.isCompiled))])->optional,
  "messageContract": record(nonempty, text()->array)->default(Dict.make()),
  "timelineTriggers": timelineTrigger->array->default([]),
  "zoneId": zoneIdentifier,
})->check(checkRuleOwnership)

let sessionSchemas: codecs = {
  conditionResult: boolean(),
  taskCancellationSchema: cancelOn,
  taskPolicySchema: taskPolicy,
  combatResetSchema: combatReset,
  contextSchema,
  encounterSchema,
  inputSchema: OrderedInputCodec.sessionInput,
  postRunSchema,
  resolvedAlertSchema: resolvedAlert,
  severitySchema: severity,
  soundSchema: sound,
  valuesSchema: values,
  stateSchema: state,
  timelineEntryId: nonempty,
  zoneIdentifier,
}

let routeSchema: t<routes> = strict({
  "encounter": unknown(),
  "id": nonempty,
  "zoneIds": zoneIdentifier->array->minItems(1)->optional,
})
