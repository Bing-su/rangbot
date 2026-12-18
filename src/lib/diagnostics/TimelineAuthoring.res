open TimelineInspection

type recording = TimelineRecordingCodec.recording
@val @scope("JSON") external displayJson: 'a => string = "stringify"

@get external inputValue: {..} => string = "value"
@val external stringOfError: exn => string = "String"

let read = async (file, source, text) => {
  if RecordingFile.tooLarge(file) {
    JsError.throwWithMessage(text("timelineAuthoring.tooLarge"))
  }
  let contents = await RecordingFile.readText(file)
  let value = JSON.parseOrThrow(contents)
  switch ZodSchema.safeParse(TimelineRecordingCodec.browserProjection, value).data {
  | Some(projection) =>
    let expected = await sourceSha256(source)
    if expected != projection.timelineHash {
      JsError.throwWithMessage(text("timelineAuthoring.wrongTimeline"))
    }
    projection.recording
  | None => ZodSchema.parse(TimelineRecordingCodec.recordingSchema, value)
  }
}

let ms = time => Float.toString(time) ++ " ms"
let cellClass = "p-2"

module DeclarationTable = {
  @react.component
  let make = (~rows, ~text) =>
    <div
      className="max-h-[36rem] overflow-auto rounded-md border"
      tabIndex=0
      role="region"
      ariaLabel={text("timelineAuthoring.rows")}
    >
      <table className="w-full text-left text-xs">
        <thead className="sticky top-0 bg-background">
          <tr>
            {["event", "time", "sync", "exit"]
            ->Array.map(key =>
              <th key scope="col" className=cellClass>
                {React.string(text("timelineAuthoring." ++ key))}
              </th>
            )
            ->React.array}
          </tr>
        </thead>
        <tbody>
          {rows
          ->Array.map(row =>
            <tr key={row.key} className="border-t align-top">
              <td className="max-w-80 break-words p-2">
                <p className="font-medium"> {React.string(row.name)} </p>
                <code className="break-all"> {React.string(row.id)} </code>
                {row.owner
                ->Option.map(owner =>
                  <p className="break-all text-muted-foreground"> {React.string(owner)} </p>
                )
                ->Option.getOr(React.null)}
                <p className="text-muted-foreground">
                  {React.string(row.authored.path ++ ":" ++ Int.toString(row.authored.line))}
                </p>
              </td>
              <td className="whitespace-nowrap p-2">
                <p>
                  {React.string(
                    text("timelineAuthoring.relative") ++ " " ++ ms(row.authored.relativeMs),
                  )}
                </p>
                <p> {React.string(text("timelineAuthoring.expanded") ++ " " ++ ms(row.atMs))} </p>
                <p>
                  {React.string(text("timelineAuthoring.duration") ++ " " ++ ms(row.durationMs))}
                </p>
              </td>
              <td className=cellClass>
                {row.syncs
                ->Array.mapWithIndex((sync, index) =>
                  <React.Fragment key={Int.toString(index)}>
                    <p className="whitespace-nowrap">
                      {React.string(
                        "[" ++
                        Float.toString(sync.startMs) ++
                        ", " ++
                        Float.toString(sync.endMs) ++
                        ") ms · " ++
                        sync.kind,
                      )}
                    </p>
                    <code className="break-all"> {React.string(displayJson(sync.fields))} </code>
                  </React.Fragment>
                )
                ->React.array}
              </td>
              <td className=cellClass>
                {row.exits
                ->Array.mapWithIndex((exit, index) =>
                  <p key={Int.toString(index)}>
                    {React.string(exit.target ++ " · " ++ ms(exit.atMs))}
                  </p>
                )
                ->React.array}
              </td>
            </tr>
          )
          ->React.array}
        </tbody>
      </table>
      {rows->Array.length == 0
        ? <p role="status" className="p-3 text-sm">
            {React.string(text("timelineAuthoring.noRows"))}
          </p>
        : React.null}
    </div>
}

let operationLabel = (operation: TimelineState.operation) =>
  ms(operation.atMs) ++ " · " ++ (operation.kind :> string) ++ " · " ++ operation.id

module Trace = {
  @react.component
  let make = (~replay: TimelineInspection.replay, ~cutoff, ~text) => <>
    <p className="text-sm">
      {React.string(
        text("timelineAuthoring.phase") ++
        " " ++
        replay.frame.phaseId->Option.getOr("—") ++
        " · " ++
        ms(cutoff),
      )}
    </p>
    <p className="text-xs text-muted-foreground">
      {React.string(text("timelineAuthoring.traceHelp"))}
    </p>
    <div
      className="max-h-80 overflow-auto rounded-md border p-2 text-xs"
      tabIndex=0
      role="region"
      ariaLabel={text("timelineAuthoring.trace")}
    >
      {replay.trace
      ->Array.filter(entry =>
        entry.operations->Array.length > 0 || entry.diagnostics->Array.length > 0
      )
      ->Array.mapWithIndex((entry, index) => {
        let observation =
          entry.sourceEventIndex->Option.map(index => Float.toString(index))->Option.getOr("—")
        let labels =
          [
            ms(entry.atMs),
            "#" ++ observation,
            entry.kind ++ " " ++ displayJson(entry.fields),
            entry.phase->Option.getOr(""),
            entry.changedPhase ? text("timelineAuthoring.changedPhase") : "",
            entry.corrected ? text("timelineAuthoring.corrected") : "",
            text("timelineAuthoring.cancelled") ++
            " " ++
            Int.toString(entry.cancelled->Array.length),
          ]
          ->Array.filter(label => label != "")
          ->Array.join(" · ")
        <p key={Int.toString(index)}>
          {React.string(labels)}
          {entry.diagnostics->Array.length > 0
            ? <code> {React.string(displayJson(entry.diagnostics))} </code>
            : React.null}
          {entry.operations
          ->Array.mapWithIndex((operation, index) => {
            let trace = switch (operation.kind, operation.previousOriginMs, operation.originMs) {
            | (TimelineState.Sync, Some(previous), Some(now)) =>
              " · " ++ Float.toString(previous) ++ " → " ++ Float.toString(now)
            | _ => ""
            }
            <code key={Int.toString(index)} className="block">
              {React.string(operationLabel(operation) ++ trace)}
            </code>
          })
          ->React.array}
        </p>
      })
      ->React.array}
      {replay.finalOperations
      ->Array.mapWithIndex((operation, index) =>
        <p key={Int.toString(index)}>
          <code> {React.string(operationLabel(operation))} </code>
        </p>
      )
      ->React.array}
    </div>
  </>
}

type loadState =
  | Empty
  | Reading(string)
  | Loaded({name: string, source: source, recording: recording})
  | Failed({name: string, message: string})
let entryClass = "h-9 w-full min-w-0 rounded-md border border-input px-2.5 py-1 text-base outline-none focus-visible:ring-2 focus-visible:ring-ring md:text-sm"

@react.component
let make = (~source: option<source>, ~text: string => string) => {
  let (showExample, setShowExample) = React.useState(() => false)
  let (filter, setFilter) = React.useState(() => "")
  let (recording, setRecording) = React.useState(() => Empty)
  let fileName = switch recording {
  | Empty => ""
  | Reading(name) | Loaded({name}) | Failed({name}) => name
  }
  let (cutoff, setCutoff) = React.useState(() => 0.0)
  let request = React.useRef(0)
  let activeSource = React.useMemo2(
    () =>
      showExample
        ? EncounterAssets.loadEncounterAssets(
            "./encounters/07-dt/raids/r12s",
          ).timeline->Option.map(compiled => TimelineDocument.Compiled(compiled))
        : source,
    (showExample, source),
  )
  let plan = React.useMemo1(() => activeSource->Option.map(inspect), [activeSource])
  let projection = React.useMemo3(() =>
    switch (activeSource, recording) {
    | (Some(active), Loaded({source, recording})) if source === active =>
      Some(replayValidated(active, recording, cutoff))
    | _ => None
    }
  , (activeSource, recording, cutoff))
  React.useLayoutEffect1(() => {
    setRecording(_ => Empty)
    setCutoff(_ => 0.0)
    Some(() => request.current = request.current + 1)
  }, [activeSource])
  let load = async (file, source) => {
    request.current = request.current + 1
    let version = request.current
    let name = RecordingFile.name(file)
    setRecording(_ => Reading(name))
    try {
      let loaded = await read(file, source, text)
      if version == request.current {
        setCutoff(_ => 0.0)
        setRecording(_ => Loaded({name, source, recording: loaded}))
      }
    } catch {
    | error =>
      if version == request.current {
        let message = switch error {
        | JsExn(error) => error->JsExn.message->Option.getOr(text("diagnosticLog.error"))
        | error => stringOfError(error)
        }
        setRecording(_ => Failed({name, message}))
      }
    }
  }
  let query = filter->String.toLowerCase
  let mode =
    projection->Option.isSome ? "timelineAuthoring.replayMode" : "timelineAuthoring.planMode"
  <section className="min-w-0 space-y-4" ariaLabel={text("timelineAuthoring.title")}>
    <div className="space-y-1">
      <h2 className="text-base font-semibold"> {React.string(text("timelineAuthoring.title"))} </h2>
      <p className="text-sm text-muted-foreground">
        {React.string(text("timelineAuthoring.description"))}
      </p>
    </div>
    <div className="flex flex-wrap gap-2">
      <BaseButton
        className="rounded-md border px-3 py-2 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring"
        onClick={() => {
          request.current = request.current + 1
          setRecording(_ => Empty)
          setCutoff(_ => 0.0)
          setShowExample(show => !show)
        }}
      >
        {React.string(
          text(showExample ? "timelineAuthoring.current" : "timelineAuthoring.example"),
        )}
      </BaseButton>
      <p className="self-center text-sm text-muted-foreground"> {React.string(text(mode))} </p>
    </div>
    {switch plan {
    | None =>
      <p role="status" className="text-sm text-muted-foreground">
        {React.string(text("timelineAuthoring.empty"))}
      </p>
    | Some(plan) =>
      let rows = plan.rows->Array.filter(row =>
        (row.id ++ " " ++ row.name ++ " " ++ row.authored.path)
        ->String.toLowerCase
        ->String.includes(query)
      )
      <>
        <div className="grid gap-3 sm:grid-cols-2">
          <label className="space-y-1 text-sm">
            {React.string(text("timelineAuthoring.filter"))}
            <input
              className=entryClass
              value=filter
              onChange={event => {
                let value = ReactEvent.Form.currentTarget(event)->inputValue
                setFilter(_ => value)
              }}
            />
          </label>
          <label className="space-y-1 text-sm">
            {React.string(text("timelineAuthoring.recording"))}
            <input
              className={entryClass ++ " file:mr-2 file:text-sm file:font-medium"}
              type_="file"
              accept=".json,application/json"
              onChange={event =>
                ReactEvent.Form.currentTarget(event)
                ->RecordingFile.take
                ->Option.forEach(file =>
                  activeSource->Option.forEach(source => load(file, source)->ignore)
                )}
            />
          </label>
        </div>
        {fileName == ""
          ? React.null
          : <p
              className="break-all text-sm"
              role="status"
              ariaBusy={switch recording {
              | Reading(_) => true
              | _ => false
              }}
            >
              {React.string(fileName)}
            </p>}
        {switch recording {
        | Empty | Reading(_) => React.null
        | Failed({message}) =>
          <p role="alert" className="text-sm text-destructive"> {React.string(message)} </p>
        | Loaded({recording}) =>
          <label htmlFor="observation-cutoff" className="block space-y-1 text-sm">
            {React.string(text("timelineAuthoring.cutoff"))}
            <NumericSetting
              id="observation-cutoff"
              value=cutoff
              minimum={Some(0.0)}
              maximum={Some(recording.endMs)}
              disabled=false
              commit={value => {
                if Float.isFinite(value) && value >= 0.0 && value <= recording.endMs {
                  setCutoff(_ => value)
                  true
                } else {
                  false
                }
              }}
            />
          </label>
        }}
        <DeclarationTable rows text />
        {projection->Option.map(replay => <Trace replay cutoff text />)->Option.getOr(React.null)}
      </>
    }}
  </section>
}
