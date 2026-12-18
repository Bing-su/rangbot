type state = dict<unknown>
type event = SessionInput.logEvent
type worldQueries = WorldState.queries
type triggerContext
type matcher = {combatTransition?: string}
type cause = {event: event, original: event, capture: state, key: option<string>}
type cancellation = {on?: matcher, matches: cause => bool, triggerId?: array<string>}
type value = unknown
type values = dict<value>
type icon
type instruction
type sound
type severity = string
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
  localState?: state,
  state?: state,
  retract?: array<string>,
  cancelTasks?: cancelTasks,
  mutable alerts?: array<decisionAlert>,
  diagnostic?: string,
}
type positionRequest = {
  targetName?: string,
  actorIds?: array<string>,
  bnpcId?: float,
  maxAgeMs: float,
  timeoutMs: float,
  notBeforeMs?: float,
  required?: array<string>,
}
type positionResult
type positionOutcome = {kind: string}
type observations = {context: triggerContext, nowMs: float, world: worldQueries, event: event}
type admissionContext = {
  ...observations,
  localState: state,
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
  initialLocalState?: unit => state,
  preRun?: admissionContext => state,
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
  localState: state,
  suppressUntilMs: float,
  ownerId: string,
  roundGroup: option<string>,
}
type executionState = RuleTransition.state<state, option<state>>
type execution = {
  task: t,
  base: executionState,
  pending: array<t>,
  active: bool,
}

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
