type runtime = Runtime.t
type appearance = ReplayRecordingPanel.appearance
type connection = ReplayRecordingPanel.connection
type output

type outputState = {recentAlerts: array<DiagnosticLog.alert>}
type captureCounts = HostClient.captureCounts
type counts = HostClient.counts

type liveStatus = {
  live: LiveStatusView.live,
  presentation: LiveStatusView.presentation,
  hasAlerts: bool,
  hasContent: bool,
  messages: LiveStatusView.messages,
}

@get external connection: runtime => connection = "connection"
@get external output: runtime => output = "output"
@get external outputState: output => outputState = "state"
@send external openConnection: runtime => unit = "openConnectionDiagnostics"
@send
external measure: (
  runtime,
  TimelineDeliveryPanel.signal,
) => promise<option<TimelineDelivery.delivery>> = "measureTimeline"

@send external countText: (LocalizedText.t, Nullable.t<unit>, string, counts) => string = "call"
@send
external captureText: (LocalizedText.t, Nullable.t<unit>, string, captureCounts) => string = "call"
@send
external deliveryText: (
  LocalizedText.t,
  Nullable.t<unit>,
  string,
  TimelineDeliveryPanel.resultFields,
) => string = "call"

@module("lucide") external activity: ShellIcon.icon = "Activity"
@module("lucide") external arrowDown: ShellIcon.icon = "ArrowDownToLine"
@module("lucide") external chevronDown: ShellIcon.icon = "ChevronDown"
@module("lucide") external circleCheck: ShellIcon.icon = "CircleCheck"
@module("lucide") external circleHelp: ShellIcon.icon = "CircleHelp"
@module("lucide") external circleX: ShellIcon.icon = "CircleX"
@module("lucide") external clipboardList: ShellIcon.icon = "ClipboardList"
@module("lucide") external clock: ShellIcon.icon = "Clock"
@module("lucide") external copy: ShellIcon.icon = "Copy"
@module("lucide") external fileText: ShellIcon.icon = "FileText"
@module("lucide") external play: ShellIcon.icon = "Play"
@module("lucide") external rerun: ShellIcon.icon = "RotateCw"
@module("lucide") external save: ShellIcon.icon = "Save"
@module("lucide") external stop: ShellIcon.icon = "Square"
@module("lucide") external discard: ShellIcon.icon = "Trash2"
@module("lucide") external upload: ShellIcon.icon = "Upload"

let icon = node => ShellIcon.render(node)
let activityIcon = icon(activity)
let copyIcon = icon(copy)
let logIcon = icon(fileText)
let packetIcon = icon(clipboardList)
let captureIcons: PacketCaptureView.icons = {
  receive: ShellIcon.render(arrowDown, ~className="size-3"),
  expand: ShellIcon.render(chevronDown, ~className="size-3"),
  help: icon(circleHelp),
  start: icon(play),
  save: icon(save),
  stop: icon(stop),
  discard: icon(discard),
  replay: icon(upload),
}
let checkIcons: DiagnosticChecks.icons = {
  failed: icon(circleX),
  manual: icon(circleHelp),
  passed: icon(circleCheck),
  pending: icon(clock),
  unavailable: icon(circleHelp),
  copy: copyIcon,
  start: icon(play),
  rerun: icon(rerun),
}

module Counts = {
  @react.component
  let make = (~counts: counts, ~translate, ~text) =>
    <section
      className="space-y-1 rounded-md bg-muted p-3 text-sm"
      ariaLabel={text("diagnostics.check.input")}
    >
      <p className="text-xs text-muted-foreground">
        {React.string(
          countText(translate, Nullable.null, "diagnostics.inputStatus.counts", counts),
        )}
      </p>
      {counts.captureCounts
      ->Option.map(capture =>
        <p>
          {React.string(
            captureText(translate, Nullable.null, "diagnostics.inputStatus.shapes", capture),
          )}
        </p>
      )
      ->Option.getOr(React.null)}
      {counts.packetProfile
      ->Option.map(profile => <p> {React.string(text("packetCapture.profile." ++ profile))} </p>)
      ->Option.getOr(React.null)}
    </section>
}

@react.component
let make = (
  ~runtime: runtime,
  ~translate: LocalizedText.t,
  ~language: string,
  ~appEntries: array<DiagnosticLog.appEntry>,
  ~status: liveStatus,
  ~counts: option<counts>,
  ~canMeasure: bool,
  ~timelineSource: option<TimelineInspection.source>,
  ~appearance: appearance,
) => {
  let model = runtime.diagnosticModel
  let state = React.useSyncExternalStore(~subscribe=model.subscribe, ~getSnapshot=model.getSnapshot)
  let recentAlerts = runtime->output->outputState
  let text = key => LocalizedText.text(translate, key)
  let selectMain = section => model.selectTab(section == "developer" ? "capture" : section)
  let section = switch state.tab {
  | "test" | "log" => state.tab
  | _ => "developer"
  }
  let test =
    <>
      {counts->Option.map(counts => <Counts counts translate text />)->Option.getOr(React.null)}
      <DiagnosticChecks
        runs={state.runs}
        running={state.running}
        execute={check => model.executeDiagnostic(check)->ignore}
        showLog=model.showDiagnosticLog
        showPackets={() => model.selectTab("capture")}
        preview=model.previewDiagnostic
        confirm=model.confirmDiagnosticAction
        translate
        icons=checkIcons
      />
      <LiveStatusView
        live={status.live}
        presentation={status.presentation}
        hasAlerts={status.hasAlerts}
        hasContent={status.hasContent}
        messages={status.messages}
      />
      {canMeasure
        ? <TimelineDeliveryPanel
            measure={signal => measure(runtime, signal)}
            label=text
            translate={(key, fields) => deliveryText(translate, Nullable.null, key, fields)}
            language
            icon=activityIcon
          />
        : React.null}
      <HostVersions versions={state.hostInfo} text load={() => model.showPluginInfo()->ignore} />
    </>
  let log =
    <DiagnosticLog
      recordExecution={state.recordExecution}
      setRecordExecution=model.setRecordExecution
      language
      appEntries
      hostEntries={state.hostLogEntries}
      recentAlerts={recentAlerts.recentAlerts}
      translate
      runs={state.runs}
      filter={state.logFilter}
      clearFilter=model.clearFilter
      copyIcon
    />
  let developer =
    <PanelTabs
      selected={state.tab}
      select={tab => model.selectTab(tab)}
      label={text("navigation.developer")}
      intro=None
      border=false
      pages={[
        {
          id: "capture",
          label: text("packetCapture.title"),
          panelClass: "pt-2",
          icon: packetIcon,
          content: <PacketCaptureView
            translate language showDiagnostics={() => openConnection(runtime)} icons=captureIcons
          />,
        },
        {
          id: "timeline",
          label: text("timelineAuthoring.title"),
          panelClass: "min-w-0 pt-2",
          content: <TimelineAuthoring source=timelineSource text />,
        },
        {
          id: "replay",
          label: text("replay.recording.title"),
          panelClass: "pt-2",
          content: <ReplayRecordingPanel
            connection={connection(runtime)} translate language appearance
          />,
        },
      ]}
    />
  <PanelTabs
    selected=section
    select=selectMain
    label={text("navigation.diagnostics")}
    intro=None
    border=true
    pages={[
      {
        id: "test",
        label: text("navigation.fullTest"),
        icon: activityIcon,
        content: test,
        panelClass: "space-y-4 pt-2",
      },
      {
        id: "log",
        label: text("navigation.log"),
        icon: logIcon,
        content: log,
        panelClass: "space-y-4 pt-2",
      },
      {
        id: "developer",
        label: text("navigation.developer"),
        content: developer,
        panelClass: "pt-2",
      },
    ]}
  />
}
