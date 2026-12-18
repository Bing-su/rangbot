type kind =
  | @as("engineExecution") EngineExecution
  | @as("contentError") ContentError
  | @as("connecting") Connecting
  | @as("connected") Connected
  | @as("timeout") Timeout
  | @as("reconnecting") Reconnecting
  | @as("inputError") InputError
  | @as("inputPreparationError") InputPreparationError
  | @as("inputLost") InputLost
  | @as("timelineUnresolved") TimelineUnresolved
  | @as("timelineSkipped") TimelineSkipped
  | @as("timelineError") TimelineError
  | @as("overlayError") OverlayError
  | @as("speechError") SpeechError
  | @as("soundError") SoundError
  | @as("settingsError") SettingsError

type level = | @as("info") Info | @as("warning") Warning | @as("error") Error
type entry = {
  kind: kind,
  level: level,
  time: float,
  detail?: string,
  execution?: ExecutionRecord.t,
  failures?: array<SessionFrame.contentFailure>,
}
type severity = | @as("info") InfoAlert | @as("alert") Alert | @as("alarm") Alarm
type alert = {display: bool, key: string, severity: option<severity>, time: float}

external kindText: kind => string = "%identity"
external levelText: level => string = "%identity"
external severityText: severity => string = "%identity"

let limit = 100

let appendEntry = (entries: array<entry>, entry: entry) => {
  // Keep debug execution and connection/error history in separate quotas.
  let isExecution = entry.kind == EngineExecution
  let group = (item: entry) => (item.kind == EngineExecution) == isExecution
  let discard = ref(entries->Array.filter(group)->Array.length - limit + 1)
  entries
  ->Array.filter(item => {
    if discard.contents > 0 && group(item) {
      discard := discard.contents - 1
      false
    } else {
      true
    }
  })
  ->Array.concat([entry])
}

let append = (entries, kind, time, detail) => {
  let level = switch kind {
  | Timeout | InputLost | TimelineUnresolved | TimelineSkipped => Warning
  | InputError
  | InputPreparationError
  | ContentError
  | TimelineError
  | OverlayError
  | SpeechError
  | SoundError
  | SettingsError =>
    Error
  | _ => Info
  }
  let entry: entry = {kind, level, time}
  let entry = switch detail {
  | None => entry
  | Some(detail) => {...entry, detail}
  }
  appendEntry(entries, entry)
}

let appendAlert = (entries: array<alert>, entry) =>
  entries->Array.concat([entry])->Array.slice(~start=-limit)

let appendExecution = (entries, frame: SessionFrame.t, time, recordExecution) => {
  let failures = frame.contentFailures->Array.length > 0
  if recordExecution != Some(true) {
    failures
      ? appendEntry(
          entries,
          {kind: ContentError, level: Error, time, failures: frame.contentFailures},
        )
      : entries
  } else if (
    !frame.cleared &&
    frame.ruleTrace->Array.length +
    frame.alerts->Array.length +
    frame.alertChanges->Array.length +
    frame.contentFailures->Array.length +
    frame.positionRequests->Array.length == 0
  ) {
    entries
  } else {
    appendEntry(
      entries,
      {
        kind: failures ? ContentError : EngineExecution,
        level: failures ? Error : Info,
        time,
        execution: ExecutionRecord.executionRecord(frame),
      },
    )
  }
}

type append = (array<entry>, kind, float, option<string>) => array<entry>
type appendAlert = (array<alert>, alert) => array<alert>
type appendExecution = (array<entry>, SessionFrame.t, float, option<bool>) => array<entry>
type api = {append: append, appendAlert: appendAlert, appendExecution: appendExecution}
let diagnostics: api = {append, appendAlert, appendExecution}
