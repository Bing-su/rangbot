type connection = LiveConnection.t

type appearance = OverlayPreview.appearance

type liveSnapshot = {recording: ReplayRecorder.recording}
type formatter
@get external snapshot: connection => unit => liveSnapshot = "getSnapshot"
@get external subscribe: connection => (unit => unit) => unit => unit = "subscribe"
@get external arm: connection => unit => unit = "recordNextSession"
@get external stop: connection => unit => unit = "stopRecording"
@get external discard: connection => unit => unit = "discardRecording"

@new @scope("Intl") external formatter: string => formatter = "NumberFormat"
@send external formatBytes: (formatter, int) => string = "format"
@module("lucide") external radio: ShellIcon.icon = "Radio"
@module("lucide") external download: ShellIcon.icon = "Download"
@module("lucide") external file: ShellIcon.icon = "FileJson"

let radioIcon = ShellIcon.render(radio)
let downloadIcon = ShellIcon.render(download)
let fileIcon = ShellIcon.render(file)

@react.component
let make = (
  ~connection: connection,
  ~translate: LocalizedText.t,
  ~language: string,
  ~appearance: appearance,
) => {
  let numbers = React.useMemo1(() => formatter(language), [language])
  let text = key => LocalizedText.text(translate, key)
  let recorder =
    <ReplayRecorder
      subscribe={subscribe(connection)}
      getSnapshot={() => snapshot(connection)().recording}
      arm={arm(connection)}
      stop={stop(connection)}
      discard={discard(connection)}
      save={signal => ReplayExport.save(connection, signal)}
      statusLabel={status => text("replay.recording.status." ++ status)}
      formatBytes={bytes => formatBytes(numbers, bytes)}
      radio=radioIcon
      download=downloadIcon
      file=fileIcon
      labels={{
        title: text("replay.recording.title"),
        arm: text("replay.recording.arm"),
        stop: text("replay.recording.stop"),
        save: text("replay.recording.save"),
        discard: text("replay.recording.discard"),
        privacy: text("replay.recording.privacy"),
        file: text("replay.inspection.file"),
        details: text("replay.recording.details"),
        description: text("replay.recording.description"),
        saving: text("replay.recording.saving"),
        failed: text("replay.recording.exportFailed"),
      }}
    />
  <ReplayInspectionPanel translate uiLanguage=language appearance recorder />
}
