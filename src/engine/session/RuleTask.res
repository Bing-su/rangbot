type memory = unknown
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
type timerAction =
  | @as("after") After | @as("keep") Keep | @as("replace") Replace | @as("cancel") Cancel
type timer = {action: timerAction, delayMs: float, capture: state}
type decision = {
  timers?: array<timer>,
  localState?: memory,
  state?: state,
  retract?: array<string>,
  cancelTasks?: cancelTasks,
  mutable alerts?: array<decisionAlert>,
  diagnostic?: string,
}
type positionRequest = PositionQuery.request
type positionResult = PositionQuery.reply
type positionOutcome = PositionQueryFields.outcome
type localContract = {
  groupFactory: bool,
  read: memory => option<memory>,
  finish: decision => option<decision>,
}
type observations = {context: triggerContext, nowMs: float, world: worldQueries, event: event}
type admissionContext = {
  ...observations,
  localState: memory,
  state: option<state>,
}
type continuation = {
  ...admissionContext,
  capture: state,
  query?: positionOutcome,
}
type clock<'message> = {
  pending: 'message => bool,
  remaining: 'message => option<float>,
}
type postRunContext = {
  clock: clock<unknown>,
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
  route?: admissionContext => option<state>,
  id: string,
  groupId?: string,
  policyId?: string,
  collect?: admissionContext => memory,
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
  localContract: localContract,
  initialLocalState?: unit => memory,
  preRun?: admissionContext => memory,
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
  timerDepth?: int,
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
type suppression = {trigger: string, untilMs: float}
type local = {
  localState: memory,
  suppressions: array<suppression>,
  ownerId: string,
  roundGroup: option<string>,
}
type executionState = RuleTransition.state<memory, option<state>>
type execution = {
  task: t,
  base: executionState,
  pending: array<t>,
  active: bool,
}

@val @scope("JSON") external encodeKey: ((string, string, option<string>)) => string = "stringify"
let stateKey = (id, ownerId, instance) => encodeKey((id, ownerId, instance))
let stateOwner = (rule: definition) => rule.groupId->Option.getOr(rule.id)
let triggerId = (rule: definition) => rule.policyId->Option.getOr(stateOwner(rule))

let suppressed = (local: local, rule, nowMs) =>
  local.suppressions->Array.some(window =>
    window.trigger == triggerId(rule) && nowMs < window.untilMs
  )

let suppressions = (previous: option<local>) =>
  previous->Option.mapOr([], local => local.suppressions)

// Deadlines belong to reactions, but expire with the enclosing mechanic instance.
let admittedWindows = (previous, rule, nowMs, untilMs) => {
  let current = suppressions(previous)
  if untilMs <= nowMs {
    current
  } else {
    let active = current->Array.filter(window => nowMs < window.untilMs)
    active->Array.concat([{trigger: triggerId(rule), untilMs}])
  }
}

let slot = (task: t): RuleTransition.slot => {
  stateKey: task.stateKey,
  trigger: triggerId(task.rule),
  taskKey: task.taskKey,
  policy: task.rule.task->Option.flatMap(rule => rule.policy),
}
let timing = (task: t): RuleSchedule.timing => {
  dueMs: task.dueMs,
  sequence: task.sequence,
  order: task.order,
}

@module("es-toolkit") external sameMessage: (state, state) => bool = "isEqual"

let matchesTimer = (stateKey, capture, other: t) =>
  other.timerDepth->Option.isSome &&
  other.stateKey == stateKey &&
  sameMessage(other.capture, capture)

// The in-flight delivery has already left the queue. A sibling due on
// this same tick is still pending, with zero milliseconds remaining.
let clock = (task: t, queue: array<t>): clock<unknown> => {
  let remaining = message => {
    let capture = dict{"message": message}
    queue->Array.reduce(None, (earliest, other) =>
      if matchesTimer(task.stateKey, capture, other) {
        let ms = max(0.0, other.dueMs -. task.dueMs)
        Some(min(earliest->Option.getOr(ms), ms))
      } else {
        earliest
      }
    )
  }
  let pending = message =>
    queue->Array.some(matchesTimer(task.stateKey, dict{"message": message}, _))
  {pending, remaining}
}
