type reset = {combatTransition?: string}
// SessionCodecs accepts either a combat transition or a validated log matcher.
external resetMatcher: reset => RuleMatcher.matcher = "%identity"
let logReset = (reset: reset) =>
  reset.combatTransition->Option.isNone ? Some(resetMatcher(reset)) : None

type ruleTemplate = {
  display?: bool,
  countdownMs?: float,
  durationMs?: float,
  icon?: RuleTask.icon,
  severity?: RuleTask.severity,
  sound?: RuleTask.sound,
  speechKey?: string,
}
type suppression = {group: string, durationMs: float}
type conditionContext = {state: option<RuleTask.state>}
type cueTrigger = {
  ...ruleTemplate,
  entryId: string,
  beforeMs: float,
  outputId?: string,
  delayMs?: float,
  order?: float,
  messageKey: string,
  suppression?: suppression,
  elapsedValueKey?: string,
  waitMs?: float,
  condition?: conditionContext => unknown,
  resolve?: (WorldState.queries, option<RuleTask.state>) => unknown,
  resolveParameters?: array<string>,
}
type encounter = {
  id: string,
  contentSettings?: ContentOptions.settings,
  timeline?: unknown,
  mechanicRounds: array<MechanicRounds.definition>,
  zoneId: string,
  rootActor?: SessionInput.logEvent => option<string>,
  resetOn: array<reset>,
  encounterLogRules: array<RuleTask.definition>,
  initialState?: unit => RuleTask.state,
  timelineTriggers: array<cueTrigger>,
  messageContract: dict<array<string>>,
}
type world = WorldState.t
type context = ReplayTypes.context
type authorOrder = {sequence: float, order: float}
type timelineOwner = {scopeId: string, occurrenceId: string}
type alert = {
  ...ruleTemplate,
  instruction?: RuleTask.instruction,
  contentId?: string,
  messageKey: string,
  dueMs: float,
  authorOrder?: authorOrder,
  timelineOwner?: timelineOwner,
  outputId?: string,
  scope?: string,
  values?: RuleTask.values,
}
type wait = {
  alert: alert,
  elapsedValueKey: string,
  startedMs?: float,
  waitMs: float,
}
type history = Map.t<string, float>
type structured = {
  signalKinds: TimelineSubscription.kindSet,
  abilityExecutionFilter: option<TimelineSubscription.abilityExecutionFilter>,
  chatRules: array<TimelineSubscription.chatRule>,
  frame: TimelineState.frame,
  waits: array<wait>,
  cueLastAt: option<history>,
}
type actionObservation = {execution?: ActionExecutions.execution, skipTimelineAbility?: bool}
type outputOwner = {ownerId: string, active: bool}
type sharedState = RuleTask.state
type positionRequest = RuleTask.issuedPosition
type logRuleTask = RuleTask.t
type localRule = RuleTask.local
type trace = {
  contentId?: string,
  ruleId: string,
  ownerId: string,
  sequence: float,
  invocation: float,
  atMs: float,
  stage: string,
  reason: string,
}
type contentFailure = {contentId?: string, hook: string, messageKey: string, reason: string}
type outputOperation =
  | @as("emitted") Emitted
  | @as("updated") Updated
  | @as("restored") Restored
@tag("kind")
type alertChange =
  | @as("retract") Retract({id: string})
  | @as("upsert") Upsert({id: string, operation: outputOperation, alert: alert})
type triggerContext = RuleTask.triggerContext

type t = {
  alerts: array<alert>,
  alertChanges: array<alertChange>,
  outputOwners: Map.t<string, outputOwner>,
  contentFailures: array<contentFailure>,
  ruleTrace: array<trace>,
  context: context,
  triggerContext: triggerContext,
  mutable sharedState: option<sharedState>,
  mutable mechanicOwner: option<string>,
  cancellationTriggers: Set.t<string>,
  mutable positionRequests: array<positionRequest>,
  mutable logRuleTasks: array<logRuleTask>,
  logRuleState: Map.t<string, localRule>,
  invocationOffset: float,
  actionObservation: option<actionObservation>,
  mutable pending: array<alert>,
  positionSequenceFloor: float,
  elapsedMs: float,
  sequence: option<float>,
  inputKind: option<string>,
  zoneId: option<string>,
  encounter: encounter,
  rootActorId: option<string>,
  defeatedActorId: option<string>,
  encounterReset: option<SessionLifecycle.reset>,
  sourceChange: option<SessionLifecycle.sourceChange>,
  mutable rounds: MechanicRounds.t,
  initialZonePending: bool,
  world: world,
  job: option<int>,
  playerId: option<string>,
  playerName: option<string>,
  role: option<string>,
  messages: array<SessionInput.message>,
  record: option<SessionInput.logRecord>,
  logEvent: option<SessionInput.logEvent>,
  cleared: bool,
  actionExecutions: ActionExecutions.history,
  executionAbilityIds: option<Set.t<string>>,
  mutable structured: option<structured>,
}
