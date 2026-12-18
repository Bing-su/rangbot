module Frame = SessionFrame

type alert = {contentId: option<string>, messageKey: string, dueMs: float}
type selection = | @as("actors") Actors | @as("npc") Npc | @as("name") Name
type request = {
  requestId: string,
  issuedSequence: float,
  maxAgeMs: float,
  timeoutMs: float,
  expiresAtMs: float,
  notBeforeMs: option<float>,
  selection: selection,
  required: option<array<PositionQueryFields.required>>,
}
@tag("kind")
type change =
  | @as("retract") Retract({id: string})
  | @as("upsert") Upsert({id: string, alert: alert})
type t = {
  sequence: option<float>,
  inputKind: option<string>,
  receivedAtMs: float,
  cleared: bool,
  trace: array<Frame.trace>,
  requests: array<request>,
  alerts: array<alert>,
  changes: array<change>,
  failures: array<Frame.contentFailure>,
}

let recordAlert = (alert: Frame.alert): alert => {
  contentId: alert.contentId,
  messageKey: alert.messageKey,
  dueMs: alert.dueMs,
}
let recordRequest = (request: RuleTask.issuedPosition): request => {
  requestId: request.requestId,
  issuedSequence: request.issuedSequence,
  maxAgeMs: request.maxAgeMs,
  timeoutMs: request.timeoutMs,
  expiresAtMs: request.expiresAtMs,
  notBeforeMs: request.notBeforeMs,
  required: request.required,
  selection: switch (request.actorIds, request.bnpcId) {
  | (Some(_), _) => Actors
  | (None, Some(_)) => Npc
  | _ => Name
  },
}
let recordChange = (change: Frame.alertChange): change =>
  switch change {
  | Retract({id}) => Retract({id: id})
  | Upsert({id, alert}) => Upsert({id, alert: recordAlert(alert)})
  }

// Record decisions and deadlines without actor names, captured values or raw combat records.
let executionRecord = (frame: Frame.t): t => {
  sequence: frame.sequence,
  inputKind: frame.inputKind,
  receivedAtMs: frame.elapsedMs,
  cleared: frame.cleared,
  trace: frame.ruleTrace,
  requests: frame.positionRequests->Array.map(recordRequest),
  alerts: frame.alerts->Array.map(recordAlert),
  changes: frame.alertChanges->Array.map(recordChange),
  failures: frame.contentFailures,
}
