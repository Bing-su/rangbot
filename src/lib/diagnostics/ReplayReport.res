type alert = SessionFrame.alert
type contentFailure = SessionFrame.contentFailure
type frame = RoutedSession.stepResult

@tag("kind")
type guidance =
  | @as("emitted") Emitted({time: float, alert: alert})
  | @as("updated") Updated({time: float, alert: alert})
  | @as("restored") Restored({time: float, alert: alert})
  | @as("withdrawn") Withdrawn({time: float})

type timelineFault = {kind: string, id: string, contentId: string}

type problem = {
  time: float,
  sequence: option<float>,
  gap: bool,
  sourceLost: bool,
  failures: array<contentFailure>,
  timelineFaults: array<timelineFault>,
  before: array<guidance>,
  after: array<guidance>,
}

type report = {
  processed: int,
  failures: int,
  gaps: int,
  sourceLosses: int,
  timelineFaultCount: int,
  totalRows: int,
  rows: array<guidance>,
  firstProblem: option<problem>,
}

let emptyInspection = () => {
  processed: 0,
  failures: 0,
  gaps: 0,
  sourceLosses: 0,
  timelineFaultCount: 0,
  totalRows: 0,
  rows: [],
  firstProblem: None,
}

type inspection = {append: (frame, bool) => unit, snapshot: unit => report}

let changeRow = (time, change: SessionFrame.alertChange) =>
  switch change {
  | Retract(_) => Withdrawn({time: time})
  | Upsert({operation: Emitted, alert}) => Emitted({time, alert})
  | Upsert({operation: Updated, alert}) => Updated({time, alert})
  | Upsert({operation: Restored, alert}) => Restored({time, alert})
  }

let num = flag => flag ? 1 : 0

let createReplayInspection = (): inspection => {
  let report = ref(emptyInspection())
  let suspended = ref(Set.make())
  let append = (frame: frame, sourceLost) => {
    let current = Set.make()
    let timelineFaults: array<timelineFault> = frame.state.sessions->Array.filterMap(encounter =>
      switch encounter.session.structured->Option.flatMap(state => state.frame.timelineError) {
      | Some(error) =>
        current->Set.add(encounter.id)
        suspended.contents->Set.has(encounter.id)
          ? None
          : Some({kind: (error.kind :> string), id: error.id, contentId: encounter.id})
      | None => None
      }
    )
    suspended := current
    let previous = report.contents
    let session = frame.state.session
    let gap = frame.outcome == Discontinuity
    let time = session.elapsedMs
    let failures = session.contentFailures->Array.length
    let newFaults = timelineFaults->Array.length
    let added =
      session.alerts
      ->Array.map(alert => Emitted({time, alert}))
      ->Array.concat(session.alertChanges->Array.map(change => changeRow(time, change)))
    let addedCount = added->Array.length
    let first = switch previous.firstProblem {
    | None if gap || sourceLost || failures > 0 || newFaults > 0 =>
      Some({
        time,
        sequence: session.sequence,
        gap,
        sourceLost,
        failures: session.contentFailures->Array.copy,
        timelineFaults,
        before: previous.rows->Array.slice(~start=-3),
        after: [],
      })
    | first => first
    }
    let firstProblem =
      first->Option.map(first =>
        first.after->Array.length < 3 && addedCount > 0
          ? {...first, after: first.after->Array.concat(added)->Array.slice(~start=0, ~end=3)}
          : first
      )
    report := {
        processed: previous.processed + 1,
        failures: previous.failures + failures,
        gaps: previous.gaps + num(gap),
        sourceLosses: previous.sourceLosses + num(sourceLost),
        timelineFaultCount: previous.timelineFaultCount + newFaults,
        totalRows: previous.totalRows + addedCount,
        rows: addedCount > 0
          ? previous.rows->Array.concat(added)->Array.slice(~start=-100)
          : previous.rows,
        firstProblem,
      }
  }
  {append, snapshot: () => report.contents}
}
