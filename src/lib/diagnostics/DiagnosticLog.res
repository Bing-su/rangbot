type appEntry = DiagnosticRecord.entry
type alert = DiagnosticRecord.alert
type hostEntry = HostClient.pluginEntry
type filter = {runId: string, testId: string}
type line = Test(string, DiagnosticEvidence.recorded) | Host(hostEntry) | App(appEntry)
type copyStatus = Idle | Copied | Failed
type item = {key: string, time: float, line: line}
@val @scope("Date") external parseDate: string => float = "parse"

let levels = ["all", "info", "warning", "error"]
let sources = ["all", "connection", "engine", "packets", "overlay", "audio", "settings", "test"]

let sourceKey = source =>
  switch source {
  | "all" | "engine" | "test" => "diagnosticLog." ++ source
  | _ => "diagnostics.check." ++ source
  }

let appSource = kind =>
  switch kind {
  | "connected" | "connecting" | "reconnecting" | "timeout" => "connection"
  | "overlayError" => "overlay"
  | "speechError" | "soundError" => "audio"
  | "settingsError" => "settings"
  | _ => "engine"
  }

let resultLevel = status =>
  switch status {
  | "failed" => "error"
  | "passed" => "info"
  | _ => "warning"
  }

let matches = (selected, actual) => selected == "all" || selected == actual

let visibleItems = (
  ~runs: array<DiagnosticEvidence.run>,
  ~hostEntries,
  ~appEntries: array<appEntry>,
  ~filter,
  ~level,
  ~source,
) => {
  let tests = runs->Array.flatMap(run =>
    run.results->Array.filterMap(result => {
      let visible = switch filter {
      | Some(filter) => run.runId == filter.runId && result.testId == filter.testId
      | None => matches(source, "test") && matches(level, resultLevel(result.status))
      }
      visible
        ? Some({
            key: run.runId ++ ":" ++ result.testId,
            time: parseDate(result.recordedAt),
            line: Test(run.runId, result),
          })
        : None
    })
  )
  let hosts = hostEntries->Array.filterMap((entry: hostEntry) => {
    let hostId = "host:" ++ Int.toString(entry.id)
    let visible = switch filter {
    | Some(_) =>
      tests->Array.some(item =>
        switch item.line {
        | Test(_, result) => result.logIds->Option.getOr([])->Array.includes(hostId)
        | _ => false
        }
      )
    | None => matches(level, entry.level) && matches(source, entry.source)
    }
    visible ? Some({key: hostId, time: entry.time, line: Host(entry)}) : None
  })
  let apps = switch filter {
  | Some(_) => []
  | None =>
    appEntries
    ->Array.mapWithIndex((entry: appEntry, index) => (entry, index))
    ->Array.filterMap(((entry, index)) =>
      matches(level, DiagnosticRecord.levelText(entry.level)) &&
      matches(source, appSource(DiagnosticRecord.kindText(entry.kind)))
        ? Some({key: "app:" ++ Int.toString(index), time: entry.time, line: App(entry)})
        : None
    )
  }
  apps->Array.reverse
  let timeline = tests->Array.concat(hosts)->Array.concat(apps)
  timeline->Array.sort((left, right) => Float.compare(right.time, left.time))
  timeline
}

let exportItem = item =>
  switch item.line {
  | Test(runId, result) =>
    DiagnosticEvidence.toJson({"kind": "test", "time": item.time, "runId": runId, "result": result})
  | Host(entry) => DiagnosticEvidence.toJson({"kind": "host", "time": item.time, "entry": entry})
  | App(entry) => DiagnosticEvidence.toJson({"kind": "app", "time": item.time, "entry": entry})
  }

let time = (value, language, dateTime) =>
  <time dateTime>
    {React.string(value->Date.fromTime->Date.toLocaleTimeStringWithLocale(language))}
  </time>

let iso = value => value->Date.fromTime->Date.toISOString

module Disclosure = {
  @react.component
  let make = (~summary, ~detail, ~title, ~id) =>
    <BaseAccordion.Root>
      <BaseAccordion.Item value=id>
        <div className="grid grid-cols-[1fr_auto] items-center gap-3">
          {summary}
          <BaseAccordion.Header render={<div />}>
            <BaseAccordion.Trigger
              className="group flex h-7 w-8 items-center justify-center rounded-md outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring"
              render={<button type_="button" ariaLabel={title} />}
            >
              <span
                ariaHidden=true
                className="size-2 rotate-45 border-r border-b text-muted-foreground group-data-panel-open:rotate-[225deg]"
              />
            </BaseAccordion.Trigger>
          </BaseAccordion.Header>
        </div>
        <BaseAccordion.Panel className="pb-1">
          <pre className="overflow-auto rounded bg-muted p-2">
            {React.string(JSON.stringify(detail, ~space=2))}
          </pre>
        </BaseAccordion.Panel>
      </BaseAccordion.Item>
    </BaseAccordion.Root>
}

module FilterChoice = {
  @react.component
  let make = (~id, ~label, ~value, ~choices, ~change) =>
    <div className="grid gap-1">
      <label htmlFor=id className="text-sm font-medium"> {React.string(label)} </label>
      <SettingSelect id value choices change className="min-w-32" />
    </div>
}

let statusParagraph = (status, children) =>
  DiagnosticEvidence.withStatus(
    "p",
    {"data-status": status, "className": "min-w-0 break-words"},
    children,
  )

let outline = "inline-flex min-h-8 items-center justify-center rounded-md border px-2 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"

module CopyButton = {
  @react.component
  let make = (~label, ~icon, ~disabled=false, ~copy) =>
    <BaseButton
      className={outline ++ " size-8"}
      render={<button type_="button" title=label ariaLabel=label />}
      disabled
      onClick=copy
    >
      {icon}
    </BaseButton>
}

@react.component
let make = (
  ~language: string,
  ~appEntries: array<appEntry>,
  ~hostEntries: array<hostEntry>,
  ~recentAlerts: array<alert>,
  ~translate: LocalizedText.t,
  ~runs: array<DiagnosticEvidence.run>,
  ~filter: option<filter>,
  ~clearFilter: unit => unit,
  ~recordExecution: bool,
  ~setRecordExecution: bool => unit,
  ~copyIcon: BaseTabs.element,
) => {
  let text = key => LocalizedText.text(translate, key)
  let (level, setLevel) = React.useState(() => "all")
  let (source, setSource) = React.useState(() => "all")
  let (copyStatus, setCopyStatus) = React.useState(() => Idle)
  let timeline = visibleItems(
    ~runs,
    ~hostEntries,
    ~appEntries: array<appEntry>,
    ~filter,
    ~level,
    ~source,
  )
  let copy = async data => {
    try {
      await DiagnosticEvidence.copy(data)
      setCopyStatus(_ => Copied)
    } catch {
    | _ => setCopyStatus(_ => Failed)
    }
  }
  let reset = () => {
    setLevel(_ => "all")
    setSource(_ => "all")
    clearFilter()
  }
  let copyMessage = switch copyStatus {
  | Idle => ""
  | Copied => text("diagnosticLog.copied")
  | Failed => text("common.copyFailed")
  }
  let isFiltered = filter->Option.isSome || level != "all" || source != "all"
  let choices = (items, labelKey) =>
    items->Array.map((value): SettingSelect.choice => {value, label: text(labelKey(value))})
  let line = item => {
    switch item.line {
    | Test(_, result) =>
      let label =
        text("diagnosticLog.test") ++
        " · " ++
        text("diagnostics.result." ++ result.status) ++
        " · " ++
        DiagnosticEvidence.testName(translate, result.testId)
      let summary = statusParagraph(
        result.status,
        <>
          {time(item.time, language, result.recordedAt)}
          {React.string(" · " ++ label)}
        </>,
      )
      <Disclosure id={item.key} title=label summary detail={DiagnosticEvidence.toJson(result)} />
    | Host(entry) =>
      let event = DiagnosticEvidence.labelOr(
        translate,
        "diagnosticLog.hostEvents." ++ entry.code,
        entry.code,
      )
      let label = text("diagnosticLog." ++ entry.level) ++ " · " ++ event
      let summary = statusParagraph(
        entry.level,
        <>
          {time(item.time, language, iso(item.time))}
          {React.string(" · " ++ label)}
        </>,
      )
      <Disclosure id={item.key} title=label summary detail={DiagnosticEvidence.toJson(entry)} />
    | App(entry) =>
      let label =
        text("diagnosticLog." ++ DiagnosticRecord.levelText(entry.level)) ++
        " · " ++
        text(entry.kind->DiagnosticRecord.kindText->appSource->sourceKey) ++
        " · " ++
        text("diagnosticLog.event." ++ DiagnosticRecord.kindText(entry.kind))
      <>
        {statusParagraph(
          DiagnosticRecord.levelText(entry.level),
          <>
            {time(item.time, language, iso(item.time))}
            {React.string(" · " ++ label)}
          </>,
        )}
        {entry.detail
        ->Option.map(detail =>
          <p className="wrap-break-word whitespace-pre-wrap"> {React.string(detail)} </p>
        )
        ->Option.getOr(React.null)}
      </>
    }
  }
  <>
    <section className="space-y-3" ariaLabelledby="diagnostics-title">
      <h2 id="diagnostics-title" className="sr-only"> {React.string(text("navigation.log"))} </h2>
      <div className="flex items-start gap-3 py-2">
        <SwitchControl
          id="record-execution"
          checked=recordExecution
          change=setRecordExecution
          disabled=false
          className=""
          description={Some("record-execution-help")}
          invalid=None
        />
        <div className="min-w-0 space-y-1">
          <label htmlFor="record-execution" className="text-sm font-medium">
            {React.string(text("diagnosticLog.recordExecution"))}
          </label>
          <p id="record-execution-help" className="max-w-prose text-sm text-muted-foreground">
            {React.string(text("diagnosticLog.recordExecutionHelp"))}
          </p>
        </div>
      </div>
      <div className="flex flex-wrap items-end justify-between gap-3">
        {switch filter {
        | Some(filter) =>
          <div className="flex flex-wrap items-center gap-2">
            <code> {React.string(filter.testId)} </code>
            <BaseButton className=outline onClick=clearFilter>
              {React.string(text("diagnosticLog.all"))}
            </BaseButton>
          </div>
        | None =>
          <div className="flex flex-wrap gap-3">
            <FilterChoice
              id="log-level"
              label={text("diagnosticLog.level")}
              value=level
              choices={choices(levels, value => "diagnosticLog." ++ value)}
              change={value => setLevel(_ => value)}
            />
            <FilterChoice
              id="log-source"
              label={text("diagnosticLog.source")}
              value=source
              choices={choices(sources, sourceKey)}
              change={value => setSource(_ => value)}
            />
          </div>
        }}
        <div className="flex items-center gap-2">
          <span role="status" className="min-w-16 text-xs text-muted-foreground">
            {DiagnosticEvidence.withStatus(
              "span",
              {"data-status": copyStatus == Failed ? "error" : "passed", "className": ""},
              React.string(copyMessage),
            )}
          </span>
          <CopyButton
            label={text("diagnosticLog.copyLog")}
            icon=copyIcon
            disabled={timeline->Array.length == 0}
            copy={() => timeline->Array.map(exportItem)->JSON.Encode.array->copy->ignore}
          />
        </div>
      </div>
      {if timeline->Array.length == 0 {
        <div className="flex flex-wrap items-center gap-2 border-t pt-3 text-muted-foreground">
          <p>
            {React.string(text(isFiltered ? "diagnosticLog.filteredEmpty" : "diagnosticLog.empty"))}
          </p>
          {isFiltered
            ? <BaseButton className=outline onClick=reset>
                {React.string(text("diagnosticLog.clearFilters"))}
              </BaseButton>
            : React.null}
        </div>
      } else {
        <ol
          className="max-h-[55svh] select-text divide-y overflow-y-auto border-y tabular-nums [&>li]:py-2"
          ariaLabel={text("diagnosticLog.title")}
        >
          {timeline
          ->Array.map(item => <li key={item.key} className="text-sm"> {line(item)} </li>)
          ->React.array}
        </ol>
      }}
    </section>
    {if recentAlerts->Array.length > 0 {
      <section className="space-y-2 border-t pt-3" ariaLabelledby="recent-alerts-title">
        <div className="flex items-center justify-between gap-2">
          <h2 id="recent-alerts-title" className="text-sm font-semibold">
            {React.string(text("diagnosticLog.recentAlerts"))}
          </h2>
          <CopyButton
            label={text("diagnosticLog.copyAlerts")}
            icon=copyIcon
            copy={() => copy(DiagnosticEvidence.toJson(recentAlerts))->ignore}
          />
        </div>
        <ol
          className="max-h-64 select-text space-y-1 overflow-y-auto text-sm"
          ariaLabel={text("diagnosticLog.recentAlerts")}
        >
          {
            let rows = recentAlerts->Array.mapWithIndex((alert, index) => {
              let status = switch alert.severity->Option.map(DiagnosticRecord.severityText) {
              | Some("alarm") => "error"
              | Some("alert") => "warning"
              | _ => "info"
              }
              let label =
                " · " ++
                alert.key ++
                alert.severity
                ->Option.map(severity =>
                  " · " ++ text("live.severity." ++ DiagnosticRecord.severityText(severity))
                )
                ->Option.getOr("") ++ (alert.display ? "" : " · " ++ text("live.audioOnly"))
              <React.Fragment key={Int.toString(index)}>
                {DiagnosticEvidence.withStatus(
                  "li",
                  {"data-status": status, "className": ""},
                  <>
                    {time(alert.time, language, iso(alert.time))}
                    {React.string(label)}
                  </>,
                )}
              </React.Fragment>
            })
            rows->Array.reverse
            rows->React.array
          }
        </ol>
      </section>
    } else {
      React.null
    }}
  </>
}
