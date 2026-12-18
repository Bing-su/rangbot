module Evidence = DiagnosticEvidence
module Host = HostClient
type preview = DiagnosticChecks.preview
type previewStatus =
  | @as("manual") Manual
  | @as("failed") Failed
  | @as("unavailable") Unavailable
type report = (previewStatus, string) => unit
type options = {
  observations: unit => LiveConnection.observations,
  timelineSize: unit => option<Host.size>,
  frame: unit => OverlayPreview.frame,
  preview: (preview, report) => promise<unit>,
}
type state = {
  tab: string,
  recordExecution: bool,
  runs: array<Evidence.run>,
  running: bool,
  hostInfo: option<HostVersions.versions>,
  logFilter: option<DiagnosticLog.filter>,
  hostLogEntries: array<Host.pluginEntry>,
}
type patch = {
  tab?: string,
  recordExecution?: bool,
  runs?: array<Evidence.run>,
  running?: bool,
  hostInfo?: HostVersions.versions,
  logFilter?: DiagnosticLog.filter,
  hostLogEntries?: array<Host.pluginEntry>,
}
type store = ControllerStore.t<state, patch>
type methods = {
  getSnapshot: unit => state,
  subscribe: (unit => unit) => unit => unit,
  start: unit => unit => unit,
  selectTab: string => unit,
  setRecordExecution: bool => unit,
  clearFilter: unit => unit,
  executeDiagnostic: option<DiagnosticChecks.check> => promise<unit>,
  showDiagnosticLog: (string, string) => unit,
  showPluginInfo: unit => promise<unit>,
  confirmDiagnosticAction: (string, Evidence.recorded) => unit,
  previewDiagnostic: (string, preview) => promise<unit>,
}
type t = {...methods, state: state}
type getter = {get: unit => state, enumerable: bool, configurable: bool}
type currentDate
type timer
type evidenceMark = {userConfirmed: bool}
type stamped = {result: Evidence.result, recordedAt: string}
type stampFields = {recordedAt: string, durationMs: float, logIds: array<string>}
@val @scope("Object")
external stamp: (dict<unit>, Evidence.result, stampFields) => Evidence.recorded = "assign"

@val @scope("Object")
external withState: (methods, @as("state") _, getter) => t = "defineProperty"
@val @scope("Object")
external confirmed: (dict<unit>, option<JSON.t>, evidenceMark) => JSON.t = "assign"
@val @scope("crypto") external uuid: unit => string = "randomUUID"
@val @scope("performance") external now: unit => float = "now"
@new external date: unit => currentDate = "Date"
@send external isoString: currentDate => string = "toISOString"
@val @scope("globalThis") external setTimeout: (unit => unit, int) => timer = "setTimeout"
external statusText: previewStatus => string = "%identity"

let timestamp = () => date()->isoString
let sendFailed = () => Host.failedProbe({status: Host.SendFailed})
let readHost = async waitForPackets => {
  let initial = await Host.probe()
  switch ActDiagnostics.evidence(initial) {
  | Some(evidence)
    if waitForPackets &&
    evidence.packetProfile == HostProbeFields.Active &&
    evidence.packetCallbacks == 0.0 =>
    // Give the current connection a bounded receive window without starting a capture.
    await Promise.make((resolve, _) => setTimeout(() => resolve(), 1500)->ignore)
    await Host.probe()
  | _ => initial
  }
}
let probeOrFailure = async probe => {
  try {
    await probe()
  } catch {
  | _ => sendFailed()
  }
}

let create = (options: options): t => {
  let initial: state = {
    tab: "test",
    recordExecution: false,
    runs: [],
    running: false,
    hostInfo: None,
    logFilter: None,
    hostLogEntries: [],
  }
  let store: store = ControllerStore.create(initial)
  let attempts = Map.make()
  let runChecks = async check => {
    let runId = uuid()
    let startedAt = timestamp()
    let start = now()
    let probe = await probeOrFailure(() =>
      readHost(check->Option.isNone || check == Some(ActDiagnostics.Packets))
    )
    let elapsed = Math.round(now() -. start)
    let results =
      check
      ->Option.mapOr(DiagnosticChecks.checks, check => [check])
      ->Array.flatMap(check => {
        let collected = ActDiagnostics.collect(
          check,
          probe,
          options.observations(),
          options.timelineSize(),
        )
        let recordedAt = timestamp()
        collected->Array.map(result => {result, recordedAt})
      })
    if check->Option.isNone || check == Some(ActDiagnostics.Overlay) {
      let result = await DiagnosticSamples.canvas(options.frame())
      results->Array.push({result, recordedAt: timestamp()})->ignore
    }
    let selection = check->Option.mapOr("all", ActDiagnostics.name)
    let run: Evidence.run = {
      selection,
      runId,
      startedAt,
      schemaVersion: 1,
      environment: ActDiagnostics.environment(ActDiagnostics.evidence(probe)),
      results: results->Array.map(({result, recordedAt}: stamped) =>
        stamp(
          Dict.make(),
          result,
          {
            recordedAt,
            durationMs: result.testId == "connection.webview" ? elapsed : result.durationMs,
            logIds: [runId ++ ":" ++ result.testId]->Array.concat(result.logIds->Option.getOr([])),
          },
        )
      ),
    }
    store.getSnapshot().runs->Array.forEach(previous => {
      if previous.selection == selection {
        attempts->Map.delete(previous.runId)->ignore
      }
    })
    store.update(state => {
      ...state,
      runs: [run]->Array.concat(state.runs->Array.filter(run => run.selection != selection)),
      logFilter: None,
      running: false,
    })
  }

  let executeDiagnostic = async check => {
    if !store.getSnapshot().running {
      store.patch({running: true})
      await runChecks(check)->Promise.finally(() => store.patch({running: false}))
    }
  }
  let showPluginInfo = async () => {
    let probe = await probeOrFailure(Host.probe)
    store.patch({hostInfo: ActDiagnostics.environment(ActDiagnostics.evidence(probe))})
  }
  let recordDiagnosticAction = (runId, result: Evidence.result) => {
    let runs = store.getSnapshot().runs->Array.map(run => {
      if run.runId != runId {
        run
      } else {
        let entry = stamp(
          Dict.make(),
          result,
          {
            recordedAt: timestamp(),
            durationMs: result.durationMs,
            logIds: [runId ++ ":" ++ result.testId],
          },
        )
        {
          ...run,
          results: run.results
          ->Array.filter(previous => previous.testId != result.testId)
          ->Array.concat([entry]),
        }
      }
    })
    store.patch({runs: runs})
  }
  let previewDiagnostic = async (runId, kind) => {
    let start = now()
    let testId = switch kind {
    | DiagnosticChecks.Overlay => "overlay.preview"
    | DiagnosticChecks.Speech => "audio.speech"
    | DiagnosticChecks.Sound => "audio.sound"
    }
    let pending = attempts->Map.get(runId)->Option.getOr(Map.make())
    attempts->Map.set(runId, pending)
    let attempt = uuid()
    pending->Map.set(testId, attempt)
    let report = (status, code) => {
      if (
        attempts->Map.get(runId)->Option.flatMap(entries => entries->Map.get(testId)) ==
          Some(attempt)
      ) {
        recordDiagnosticAction(
          runId,
          {
            code,
            durationMs: Math.round(now() -. start),
            mode: "live",
            status: statusText(status),
            testId,
          },
        )
      }
    }
    await options.preview(kind, report)
  }
  withState(
    {
      getSnapshot: store.getSnapshot,
      subscribe: store.subscribe,
      start: () => Host.listenPluginLog(entries => store.patch({hostLogEntries: entries})),
      selectTab: tab => store.patch({tab: tab}),
      setRecordExecution: enabled => store.patch({recordExecution: enabled}),
      clearFilter: () => store.update(state => {...state, logFilter: None}),
      executeDiagnostic,
      showDiagnosticLog: (runId, testId) => store.patch({logFilter: {runId, testId}, tab: "log"}),
      showPluginInfo,
      confirmDiagnosticAction: (runId, result) => {
        attempts
        ->Map.get(runId)
        ->Option.forEach(entries => entries->Map.delete(result.testId)->ignore)
        recordDiagnosticAction(
          runId,
          {
            ...(result :> Evidence.result),
            actual: confirmed(Dict.make(), result.actual, {userConfirmed: true}),
            code: "USER_CONFIRMED",
            status: "passed",
          },
        )
      },
      previewDiagnostic,
    },
    {get: store.getSnapshot, enumerable: true, configurable: true},
  )
}
