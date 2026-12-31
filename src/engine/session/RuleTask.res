type state = dict<unknown>
type event = SessionInput.logEvent
type worldQueries = WorldState.queries
type triggerContext
type matcher = RuleMatcher.matcher
type cause = {event: event, original: event, capture: state, key: option<string>}
type cancellation = {on?: matcher, matches: cause => bool, triggerId?: array<string>}
@unboxed type value = Text(string) | Number(float)
type values = dict<value>
type icon = CombatIcon.id
type instruction = Instruction.scene
type sound
type severity = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm
type decisionAlert = {
  id?: string,
  messageKey: string,
  expiresAtMs?: float,
  display?: bool,
  countdownMs?: float,
  durationMs?: float,
  icon?: icon,
  severity?: severity,
  sound?: sound,
  speechKey?: string,
  values?: values,
  instruction?: instruction,
}
type cancelTasks
type decision = {
  localState?: values,
  state?: state,
  retract?: array<string>,
  cancelTasks?: cancelTasks,
  mutable alerts?: array<decisionAlert>,
  diagnostic?: string,
}
type positionRequest = PositionQuery.request
type positionResult = PositionQuery.reply
type positionOutcome = PositionQueryFields.outcome
type observations = {context: triggerContext, nowMs: float, world: worldQueries, event: event}
type admissionContext = {
  ...observations,
  localState: values,
  state: option<state>,
}
type continuation = {
  ...admissionContext,
  capture: state,
  query?: positionOutcome,
}
type postRunContext = {
  ...continuation,
  outputId: option<string>,
  values: option<values>,
}
type expiryContext = {
  ...admissionContext,
  capture: state,
  lastQuery: option<positionOutcome>,
}
@unboxed type duration<'context> = Constant(float) | Calculate('context => float)
type scheduling = {
  policy?: RuleTransition.policy,
  oncePerRound?: bool,
  cancelOn?: cancellation,
  key?: continuation => option<string>,
}
type watchPolicy = {
  timeoutMs: float,
  intervalMs: float,
  until: continuation => bool,
  onExpire?: expiryContext => option<decision>,
}
type definition = {
  id: string,
  groupId?: string,
  collect?: admissionContext => values,
  scope: string,
  order?: float,
  on: matcher,
  phases?: array<string>,
  instance?: event => option<string>,
  alert?: decisionAlert,
  task?: scheduling,
  delayMs?: duration<continuation>,
  suppressMs?: duration<admissionContext>,
  request?: continuation => option<positionRequest>,
  watch?: watchPolicy,
  groupCondition?: admissionContext => bool,
  condition?: admissionContext => bool,
  initialLocalState?: unit => values,
  preRun?: admissionContext => values,
  updateState?: admissionContext => state,
  capture?: admissionContext => state,
  guard?: continuation => bool,
  resolve?: continuation => values,
  resolveParameters?: array<string>,
  outputId?: continuation => option<string>,
  postRun?: postRunContext => option<decision>,
}
type query = {request: positionRequest, id: string, issuedSequence: float}
type issueIdentity = {requestId: string, issuedSequence: float, expiresAtMs: float}
type issuedPosition = {...positionRequest, ...issueIdentity}
type watch = {...RuleSchedule.watch, lastQuery?: positionOutcome}
type t = {
  ...RuleSchedule.timing,
  rule: definition,
  event: event,
  capture: state,
  ownerId: string,
  roundGroup: option<string>,
  stateKey: string,
  taskKey: option<string>,
  invocation: float,
  watch?: watch,
  query?: query,
}
type local = {
  localState: values,
  suppressUntilMs: float,
  ownerId: string,
  roundGroup: option<string>,
}
type executionState = RuleTransition.state<values, option<state>>
type execution = {
  task: t,
  base: executionState,
  pending: array<t>,
  active: bool,
}

@val @scope("JSON") external encodeKey: ((string, string, option<string>)) => string = "stringify"
let stateKey = (id, ownerId, instance) => encodeKey((id, ownerId, instance))
let triggerId = (rule: definition) => rule.groupId->Option.getOr(rule.id)
let slot = (task: t): RuleTransition.slot => {
  stateKey: task.stateKey,
  taskKey: task.taskKey,
  policy: task.rule.task->Option.flatMap(rule => rule.policy),
}
let timing = (task: t): RuleSchedule.timing => {
  dueMs: task.dueMs,
  sequence: task.sequence,
  order: task.order,
}
