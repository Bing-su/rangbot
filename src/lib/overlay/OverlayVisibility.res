type alert

type instruction = DiagnosticPreview.instruction
type timelineEntry
type severity = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm

@get external alerts: OverlayPreview.frame => array<alert> = "alerts"
@get external timeOffset: OverlayPreview.frame => option<float> = "timeOffsetMs"
@get external remaining: alert => option<float> = "remainingMs"
@get external actionKey: alert => option<string> = "actionKey"
@get external issuedAt: alert => option<float> = "issuedAtMs"
@get external severity: alert => option<severity> = "severity"
@get external instruction: alert => option<instruction> = "instruction"
@get external icon: alert => option<CombatIcon.id> = "icon"
@get external text: alert => string = "text"
@get external timelineVisible: OverlayPreview.frame => option<bool> = "timelineVisible"
@get external timeline: OverlayPreview.frame => array<timelineEntry> = "timeline"
@get external title: OverlayPreview.frame => option<string> = "title"

let timelineEmpty = frame =>
  timelineVisible(frame) == Some(false) ||
    (timeline(frame)->Array.length == 0 && Option.isNone(title(frame)))

type illustration = {instruction: instruction, icon: option<CombatIcon.id>}
@val @scope("Object") external illustrate: (dict<unit>, alert, illustration) => alert = "assign"
@val @scope("JSON") external describe: instruction => string = "stringify"

let severityRank = severity => {
  let priorities = AlertPresentation.severityOrder
  switch severity {
  | Alarm => priorities.alarm
  | Alert => priorities.alert
  | Info => priorities.info
  }
}

let rank = alert => alert->severity->Option.getOr(Info)->severityRank

let sameVisibleAction = (previous, next) =>
  switch (actionKey(previous), issuedAt(previous)) {
  | (Some(key), Some(atMs)) if Some(key) == actionKey(next) && Some(atMs) == issuedAt(next) =>
    // A diagram can illustrate text-only guidance for the same action at the same instant.
    switch (instruction(previous), instruction(next)) {
    | (Some(left), Some(right)) => describe(left) == describe(right)
    | _ => true
    }
  | _ => false
  }

let visibleAlerts = frame => {
  let offset = frame->timeOffset->Option.getOr(0.0)
  let active =
    frame
    ->alerts
    ->Array.filter(alert =>
      switch remaining(alert) {
      | Some(ms) => ms > offset
      | None => true
      }
    )
  active->Array.sort((left, right) => Int.compare(rank(left), rank(right)))
  let result = []
  active->Array.forEach(alert => {
    let duplicate = result->Array.findIndex(previous => sameVisibleAction(previous, alert))
    switch result->Array.get(duplicate) {
    | None => result->Array.push(alert)
    | Some(previous) =>
      switch (instruction(previous), instruction(alert)) {
      | (None, Some(instruction)) =>
        let chosenIcon = switch icon(previous) {
        | Some(_) as icon => icon
        | None => icon(alert)
        }
        result->Array.set(
          duplicate,
          illustrate(Dict.make(), previous, {instruction, icon: chosenIcon}),
        )
      | _ => ()
      }
    }
  })
  result
}
