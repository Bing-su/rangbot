type check = ActDiagnostics.check

type preview = | @as("overlay") Overlay | @as("speech") Speech | @as("sound") Sound

let checks = ActDiagnostics.checks
let checkName = ActDiagnostics.name

type row = {
  check: check,
  runId: option<string>,
  results: array<DiagnosticEvidence.recorded>,
  status: string,
}

type icons = {
  failed: BaseTabs.element,
  manual: BaseTabs.element,
  passed: BaseTabs.element,
  pending: BaseTabs.element,
  unavailable: BaseTabs.element,
  copy: BaseTabs.element,
  start: BaseTabs.element,
  rerun: BaseTabs.element,
}

@val @scope("document")
external getElementById: string => Nullable.t<Dom.element> = "getElementById"
@send external focus: Dom.element => unit = "focus"

let statuses = ["failed", "unavailable", "manual", "pending", "passed"]

let resultsFor = (runs: array<DiagnosticEvidence.run>, check) => {
  let run = runs->Array.find(run => run.selection == "all" || run.selection == checkName(check))
  let results = switch run {
  | Some(run) =>
    run.results->Array.filter(result => result.testId->String.startsWith(checkName(check) ++ "."))
  | None => []
  }
  let status =
    statuses
    ->Array.find(status => results->Array.some(result => result.status == status))
    ->Option.getOr("pending")
  {check, runId: run->Option.map(run => run.runId), results, status}
}

let rowId = check => "check-" ++ checkName(check)
let checkText = check => "diagnostics.check." ++ checkName(check)
let statusText = status => "diagnostics.result." ++ status
let nextText = check => "diagnostics.next." ++ checkName(check)
let duration = value => Float.toString(value) ++ " ms"

let control = "inline-flex items-center justify-center gap-2 rounded-md px-2 py-1 font-medium outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
let outline = control ++ " border hover:bg-accent"
let link = control ++ " px-0 text-muted-foreground underline-offset-4 hover:underline"

let iconFor = (icons, status) =>
  switch status {
  | "failed" => icons.failed
  | "manual" => icons.manual
  | "passed" => icons.passed
  | "unavailable" => icons.unavailable
  | _ => icons.pending
  }

module Result = {
  @react.component
  let make = (~result: DiagnosticEvidence.recorded, ~translate, ~show, ~confirm) => {
    let text = key => LocalizedText.text(translate, key)
    let details = {"expected": result.expected, "actual": result.actual}
    <li className="space-y-1">
      <p className="flex flex-wrap items-center gap-x-2">
        <span className="font-medium">
          {React.string(DiagnosticEvidence.testName(translate, result.testId))}
        </span>
        <span>
          {React.string(
            text("diagnostics.mode." ++ result.mode) ++ " · " ++ text(statusText(result.status)),
          )}
        </span>
        <span className="tabular-nums"> {React.string(duration(result.durationMs))} </span>
      </p>
      {result.testId == "connection.webview" && result.status != "passed"
        ? <p> {React.string(text("diagnostics.connectionHelp"))} </p>
        : React.null}
      <BaseAccordion.Root>
        <BaseAccordion.Item value={result.testId}>
          <BaseAccordion.Header render={<div />}>
            <BaseAccordion.Trigger
              className="rounded-md py-1 text-xs outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring"
            >
              {React.string(text("diagnostics.technical"))}
            </BaseAccordion.Trigger>
          </BaseAccordion.Header>
          <BaseAccordion.Panel className="pb-1 text-xs" keepMounted=true>
            <p>
              <code> {React.string(result.testId)} </code>
              {React.string(" · ")}
              <code> {React.string(result.code)} </code>
            </p>
            {if result.expected->Option.isSome || result.actual->Option.isSome {
              <pre className="max-w-full overflow-auto rounded bg-muted p-2">
                {React.string(JSON.stringify(DiagnosticEvidence.toJson(details), ~space=2))}
              </pre>
            } else {
              React.null
            }}
          </BaseAccordion.Panel>
        </BaseAccordion.Item>
      </BaseAccordion.Root>
      {if result.status == "failed" {
        <BaseButton className=link onClick={() => show(result.testId)}>
          {React.string(text("navigation.log"))}
        </BaseButton>
      } else if (
        result.status == "manual" &&
          ["overlay.preview", "audio.speech", "audio.sound"]->Array.includes(result.testId)
      ) {
        <BaseButton className=outline onClick={() => confirm(result)}>
          {React.string(text("diagnostics.confirm"))}
        </BaseButton>
      } else {
        React.null
      }}
    </li>
  }
}

module Details = {
  @react.component
  let make = (~row, ~runId, ~preview, ~disabled, ~showLog, ~confirm, ~translate) => {
    let text = key => LocalizedText.text(translate, key)
    let label = text("diagnostics.details")
    let check = row.check
    let previewButton = (kind, labelKey) =>
      <BaseButton className=outline disabled onClick={() => preview(runId, kind)}>
        {React.string(text(labelKey))}
      </BaseButton>
    <BaseAccordion.Root>
      <BaseAccordion.Item value={checkName(check)}>
        <BaseAccordion.Header render={<div />}>
          <BaseAccordion.Trigger
            className="group flex w-full items-center justify-between rounded-md py-1 text-xs text-muted-foreground outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring"
            render={<button type_="button" ariaLabel={text(checkText(check)) ++ " · " ++ label} />}
          >
            {React.string(label)}
            <span
              ariaHidden=true
              className="mr-1 size-2 rotate-45 border-r border-b group-data-panel-open:rotate-[225deg]"
            />
          </BaseAccordion.Trigger>
        </BaseAccordion.Header>
        <BaseAccordion.Panel className="pb-1 text-xs">
          {switch check {
          | ActDiagnostics.Overlay =>
            <div className="mt-2 flex flex-wrap gap-1">
              {previewButton(Overlay, "diagnostics.preview")}
            </div>
          | ActDiagnostics.Audio =>
            <div className="mt-2 flex flex-wrap gap-1">
              {previewButton(Speech, "audio.playSpeech")}
              {previewButton(Sound, "audio.playSound")}
            </div>
          | _ => React.null
          }}
          <ul className="space-y-2 py-2">
            {row.results
            ->Array.map(result =>
              <Result
                key={result.testId}
                result
                translate
                show={testId => showLog(runId, testId)}
                confirm={result => confirm(runId, result)}
              />
            )
            ->React.array}
          </ul>
        </BaseAccordion.Panel>
      </BaseAccordion.Item>
    </BaseAccordion.Root>
  }
}

@react.component
let make = (
  ~runs: array<DiagnosticEvidence.run>,
  ~running: bool,
  ~execute: option<check> => unit,
  ~showLog: (string, string) => unit,
  ~showPackets: unit => unit,
  ~preview: (string, preview) => promise<unit>,
  ~confirm: (string, DiagnosticEvidence.recorded) => unit,
  ~translate: LocalizedText.t,
  ~icons: icons,
) => {
  let (copyFailed, setCopyFailed) = React.useState(() => false)
  let (previewing, setPreviewing) = React.useState(() => false)
  let text = key => LocalizedText.text(translate, key)
  let rows = checks->Array.map(check => resultsFor(runs, check))
  let next = switch rows->Array.find(row => row.status == "failed") {
  | Some(_) as failed => failed
  | None => rows->Array.find(row => row.status == "unavailable")
  }
  let copy = async run => {
    try {
      await DiagnosticEvidence.copy(run)
      setCopyFailed(_ => false)
    } catch {
    | _ => setCopyFailed(_ => true)
    }
  }
  let runPreview = async (runId, kind) => {
    setPreviewing(_ => true)
    try {
      await preview(runId, kind)
      setPreviewing(_ => false)
    } catch {
    | error =>
      setPreviewing(_ => false)
      throw(error)
    }
  }
  let copyLabel = text("diagnostics.copy")
  <section ariaLabel={text("navigation.fullTest")} ariaBusy=running className="space-y-3">
    <p className="text-sm text-muted-foreground"> {React.string(text("diagnostics.help"))} </p>
    <div className="flex flex-wrap items-center gap-2">
      <BaseButton
        className={control ++ " min-h-9 bg-primary px-3 text-sm text-primary-foreground hover:bg-primary/90"}
        disabled=running
        onClick={() => execute(None)}
      >
        {icons.start}
        {React.string(text("diagnostics.runAll"))}
      </BaseButton>
      {runs
      ->Array.get(0)
      ->Option.map(run =>
        <BaseButton
          className={outline ++ " size-9"}
          onClick={() => copy(run)->ignore}
          render={<button type_="button" title=copyLabel ariaLabel=copyLabel />}
        >
          {icons.copy}
        </BaseButton>
      )
      ->Option.getOr(React.null)}
      {running
        ? <span role="status"> {React.string(text("diagnostics.running"))} </span>
        : React.null}
      {copyFailed
        ? <span role="status"> {React.string(text("common.copyFailed"))} </span>
        : React.null}
    </div>
    {switch next {
    | Some(row) if row.check != ActDiagnostics.Connection =>
      <p className="text-sm font-medium"> {React.string(text(nextText(row.check)))} </p>
    | _ => React.null
    }}
    {if runs->Array.length > 0 {
      <div className="flex flex-wrap gap-x-4 gap-y-1 text-sm" role="status">
        {["failed", "unavailable", "manual"]
        ->Array.map(status => {
          let matching = rows->Array.filter(row => row.status == status)
          switch matching->Array.get(0) {
          | Some(first) =>
            <BaseButton
              key=status
              className={link ++ " text-sm"}
              onClick={() =>
                first.check->rowId->getElementById->Nullable.toOption->Option.forEach(focus)}
            >
              {React.string(
                text(statusText(status)) ++ ": " ++ Int.toString(matching->Array.length),
              )}
            </BaseButton>
          | None => React.null
          }
        })
        ->React.array}
      </div>
    } else {
      React.null
    }}
    <ul className="divide-y border-y">
      {rows
      ->Array.map(row => {
        let check = row.check
        let name = text(checkText(check))
        let rerunLabel = text("diagnostics.rerun") ++ " · " ++ name
        <li key={checkName(check)} id={rowId(check)} tabIndex={-1} className="py-1.5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex min-w-0 flex-wrap items-baseline gap-x-2">
              <span className="font-medium"> {React.string(name)} </span>
              {check == ActDiagnostics.Packets
                ? <BaseButton className={link ++ " text-xs"} onClick=showPackets>
                    {React.string(text("packetCapture.inventory"))}
                  </BaseButton>
                : React.null}
            </div>
            <div className="flex shrink-0 items-center gap-2">
              {DiagnosticEvidence.withStatus(
                "span",
                {
                  "data-status": row.status,
                  "className": "inline-flex items-center gap-1 text-xs text-muted-foreground",
                },
                <>
                  {iconFor(icons, row.status)}
                  {React.string(text(statusText(row.status)))}
                </>,
              )}
              {row.results->Array.length > 0
                ? <span className="hidden text-xs tabular-nums text-muted-foreground sm:inline">
                    {React.string(
                      duration(
                        row.results->Array.reduce(0.0, (total, result) =>
                          total +. result.durationMs
                        ),
                      ),
                    )}
                  </span>
                : React.null}
              <BaseButton
                className={outline ++ " size-8"}
                disabled=running
                onClick={() => execute(Some(check))}
                render={<button type_="button" title=rerunLabel ariaLabel=rerunLabel />}
              >
                {icons.rerun}
              </BaseButton>
            </div>
          </div>
          {row.status != "passed"
            ? <p className="py-1 text-sm text-muted-foreground">
                {React.string(text(nextText(check)))}
              </p>
            : React.null}
          {switch row.runId {
          | Some(runId) if row.results->Array.length > 0 =>
            <Details
              row
              runId
              preview={(runId, kind) => runPreview(runId, kind)->ignore}
              disabled={previewing || running}
              showLog
              confirm
              translate
            />
          | _ => React.null
          }}
        </li>
      })
      ->React.array}
    </ul>
  </section>
}
