type alert = OverlayFrame.alert

type instruction = Instruction.scene
type severity = RuleTask.severity = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm

let timelineEmpty = (frame: OverlayFrame.t) =>
  frame.timelineVisible == Some(false) ||
    (frame.timeline->Array.length == 0 && Option.isNone(frame.title))

@val @scope("JSON") external describe: instruction => string = "stringify"

let severityRank = severity => {
  let priorities = AlertPresentation.severityOrder
  switch severity {
  | Alarm => priorities.alarm
  | Alert => priorities.alert
  | Info => priorities.info
  }
}

let rank = (alert: alert) => alert.severity->Option.getOr(Info)->severityRank

let sameVisibleAction = (previous: alert, next: alert) =>
  switch (previous.actionKey, previous.issuedAtMs) {
  | (Some(key), Some(atMs)) if Some(key) == next.actionKey && Some(atMs) == next.issuedAtMs =>
    // A diagram can illustrate text-only guidance for the same action at the same instant.
    switch (previous.instruction, next.instruction) {
    | (Some(left), Some(right)) => describe(left) == describe(right)
    | _ => true
    }
  | _ => false
  }

let visibleAlerts = (frame: OverlayFrame.t) => {
  let offset = frame.timeOffsetMs->Option.getOr(0.0)
  let active = frame.alerts->Array.filter(alert =>
    switch alert.remainingMs {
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
      switch (previous.instruction, alert.instruction) {
      | (None, Some(instruction)) =>
        let chosenIcon = switch previous.icon {
        | Some(_) as icon => icon
        | None => alert.icon
        }
        result->Array.set(
          duplicate,
          {...previous, instruction: Some(instruction), icon: ?chosenIcon},
        )
      | _ => ()
      }
    }
  })
  result
}
