type file = ReplayFileInspection.file
type files
type translated = {kind: string, text: string}
type translationOptions = {values: option<ReplayReport.values>}
type guidanceLine = {time: string, display: string, speech: string}
type summary = {processed: int, failures: int, gaps: int, count: int}
type count = {count: int}
type stamp = {time: string}
type revision = {recorded: string, current: string}
@unboxed type sequence = Index(float) | Unknown(string)
type observation = {sequence: sequence}

@module("virtual:rangbot-build") external revision: string = "buildRevision"
@module("../../engine/ContentRuntime.res.js") @scope("content")
external translateContent: (ReplayCatalogs.catalog, string, translationOptions) => translated =
  "translate"
@get external files: {..} => Nullable.t<files> = "files"
@send external item: (files, int) => Nullable.t<file> = "item"
@set external resetFile: ({..}, string) => unit = "value"
@send external click: Dom.element => unit = "click"
@send external fixed: (float, int) => string = "toFixed"
@val @scope("globalThis") external reportError: exn => unit = "reportError"
@send external summaryText: (LocalizedText.t, Nullable.t<unit>, string, summary) => string = "call"
@send external countText: (LocalizedText.t, Nullable.t<unit>, string, count) => string = "call"
@send external stampText: (LocalizedText.t, Nullable.t<unit>, string, stamp) => string = "call"
@send
external revisionText: (LocalizedText.t, Nullable.t<unit>, string, revision) => string = "call"
@send
external observationText: (LocalizedText.t, Nullable.t<unit>, string, observation) => string =
  "call"

@module("lucide") external upload: ShellIcon.icon = "FileUp"
@module("lucide") external warning: ShellIcon.icon = "TriangleAlert"
let fileIcon = ShellIcon.render(upload)
let problemIcon = ShellIcon.render(warning)

let seconds = ms => fixed(ms /. 1000.0, 3)

let kindAndTime = (row: ReplayReport.guidance) =>
  switch row {
  | Emitted({time}) => ("emitted", time)
  | Updated({time}) => ("updated", time)
  | Restored({time}) => ("restored", time)
  | Withdrawn({time}) => ("withdrawn", time)
  }

let rowAlert = (row: ReplayReport.guidance) =>
  switch row {
  | Emitted({alert}) | Updated({alert}) | Restored({alert}) => Some(alert)
  | Withdrawn(_) => None
  }

let translateRow = (row, catalogs, text) => {
  let (_, time) = kindAndTime(row)
  let time = seconds(time)
  switch rowAlert(row) {
  | None => {time, display: text("replay.inspection.withdrawn"), speech: ""}
  | Some(alert) =>
    let catalog = ReplayCatalogs.get(catalogs, alert.contentId->Option.getOr(""))
    let render = key =>
      switch catalog {
      | Some(catalog) =>
        let translated = translateContent(catalog, key, {values: alert.values})
        translated.kind == "translated"
          ? translated.text
          : text("replay.inspection.missingTranslation")
      | None => text("replay.inspection.missingTranslation")
      }
    {
      time,
      display: alert.display == Some(false) ? "" : render(alert.messageKey),
      speech: alert.speechKey->Option.map(render)->Option.getOr(""),
    }
  }
}

let reportSummary = (report: ReplayReport.report, translate) => {
  let summary = summaryText(
    translate,
    Nullable.null,
    "replay.inspection.summary",
    {
      processed: report.processed,
      failures: report.failures,
      gaps: report.gaps,
      count: report.totalRows,
    },
  )
  let parts = [summary]
  if report.sourceLosses > 0 {
    parts->Array.push(
      countText(
        translate,
        Nullable.null,
        "replay.inspection.sourceLossSummary",
        {count: report.sourceLosses},
      ),
    )
  }
  if report.timelineFaultCount > 0 {
    parts->Array.push(
      countText(
        translate,
        Nullable.null,
        "replay.inspection.timelineFaultSummary",
        {count: report.timelineFaultCount},
      ),
    )
  }
  parts->Array.join(" · ")
}

let describe = (
  issue: ReplayReport.problem,
  catalogs,
  translate,
  text,
): ReplayInspectionView.problem => {
  let evidence = []
  let sequence = issue.sequence->Option.map(index => Index(index))->Option.getOr(Unknown("—"))
  if issue.gap {
    evidence->Array.push(
      observationText(
        translate,
        Nullable.null,
        "replay.inspection.gapEvidence",
        {sequence: sequence},
      ),
    )
  }
  if issue.sourceLost {
    evidence->Array.push(
      observationText(
        translate,
        Nullable.null,
        "replay.inspection.sourceLossEvidence",
        {sequence: sequence},
      ),
    )
  }
  issue.failures->Array.forEach(failure => {
    let label =
      [
        text("replay.inspection.failure." ++ failure.reason),
        failure.contentId->Option.getOr(""),
        failure.hook,
        failure.messageKey,
      ]
      ->Array.filter(part => part != "")
      ->Array.join(" · ")
    evidence->Array.push(label)
  })
  issue.timelineFaults->Array.forEach(fault =>
    evidence->Array.push(
      text("replay.inspection.timelineFault." ++ fault.kind) ++
      " · " ++
      fault.contentId ++
      " · " ++
      fault.id,
    )
  )
  let describeRows = rows =>
    rows->Array.map(entry => {
      let row = translateRow(entry, catalogs, text)
      row.time ++ " · " ++ (row.display == "" ? row.speech : row.display)
    })
  {
    heading: stampText(
      translate,
      Nullable.null,
      "replay.inspection.firstProblem",
      {time: seconds(issue.time)},
    ),
    evidence,
    before: {heading: text("replay.inspection.before"), rows: describeRows(issue.before)},
    after: {heading: text("replay.inspection.after"), rows: describeRows(issue.after)},
  }
}

@react.component
let make = (
  ~translate: LocalizedText.t,
  ~uiLanguage: string,
  ~appearance: OverlayPreview.appearance,
  ~recorder: React.element,
) => {
  let text = key => LocalizedText.text(translate, key)
  let (inspection, _) = React.useState(ReplayFileInspection.create)
  React.useLayoutEffect1(() => Some(inspection.dispose), [inspection])
  let snapshot = React.useSyncExternalStore(
    ~subscribe=inspection.subscribe,
    ~getSnapshot=inspection.getSnapshot,
  )
  let input = React.useRef(Nullable.null)
  let load = event => {
    let target = ReactEvent.Form.currentTarget(event)
    target
    ->files
    ->Nullable.toOption
    ->Option.flatMap(files => files->item(0)->Nullable.toOption)
    ->Option.forEach(file => {
      resetFile(target, "")
      inspection.load(file)
      ->Promise.catch(error => {
        reportError(error)
        Promise.resolve()
      })
      ->ignore
    })
  }
  let report = snapshot.report
  let rows = report.rows->Array.mapWithIndex((entry, index) => {
    let row = translateRow(entry, snapshot.catalogs, text)
    let (kind, _) = kindAndTime(entry)

    (
      {
        id: report.totalRows - report.rows->Array.length + index,
        time: row.time,
        display: row.display == "" ? text("replay.inspection.noDisplay") : row.display,
        detail: text("replay.inspection.change." ++ kind),
        speech: text("replay.inspection.speech") ++
        " · " ++ (row.speech == "" ? "—" : row.speech),
      }: ReplayInspectionView.row
    )
  })
  let mismatch = snapshot.recordedRevision->Option.flatMap(recorded =>
    recorded != revision
      ? Some(
          (
            {
              heading: text("replay.inspection.buildMismatch"),
              details: revisionText(
                translate,
                Nullable.null,
                "replay.inspection.differentBuild",
                {recorded, current: revision},
              ),
            }: ReplayInspectionView.buildMismatch
          ),
        )
      : None
  )
  <ReplayInspectionView
    labels={{
      title: text("replay.inspection.title"),
      openFile: text("replay.inspection.openFile"),
      cancel: text("replay.inspection.cancel"),
      jump: text("replay.inspection.jumpToProblem"),
      time: text("replay.inspection.time"),
      display: text("replay.inspection.display"),
      retention: text("replay.inspection.retention"),
      noContext: text("replay.inspection.noContext"),
    }}
    fileInput={<input
      ref={ReactDOM.Ref.domRef(input)}
      className="hidden"
      ariaLabel={text("replay.inspection.file")}
      type_="file"
      accept=".json,application/json"
      onChange=load
    />}
    recorder
    playback={snapshot.playback->Option.map(playback =>
      <ReplayPlaybackView
        key={Int.toString(snapshot.request)}
        timeline={playback.timeline}
        contentLanguage={playback.contentLanguage}
        appearance
        uiLanguage
        catalogs={snapshot.catalogs}
        translate
      />
    )}
    openFile={() => input.current->Nullable.toOption->Option.forEach(click)}
    cancel={inspection.cancel}
    running={snapshot.status == ReplayFileInspection.Running}
    invalid={snapshot.status == ReplayFileInspection.Invalid ||
      snapshot.status == ReplayFileInspection.TooLarge}
    status={text("replay.inspection.status." ++ ReplayFileInspection.statusId(snapshot.status))}
    fileName={snapshot.fileName}
    description={snapshot.status == ReplayFileInspection.Empty
      ? Some(text("replay.inspection.description"))
      : None}
    summary={report.processed > 0 || snapshot.status == ReplayFileInspection.Complete
      ? Some(reportSummary(report, translate))
      : None}
    mismatch
    rows
    request={snapshot.request}
    problem={report.firstProblem->Option.map(issue =>
      describe(issue, snapshot.catalogs, translate, text)
    )}
    fileIcon
    problemIcon
  />
}
