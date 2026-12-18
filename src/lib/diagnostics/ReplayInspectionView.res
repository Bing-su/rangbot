@send external focus: Dom.element => unit = "focus"

type row = {id: int, time: string, display: string, detail: string, speech: string}

type context = {heading: string, rows: array<string>}

type problem = {
  heading: string,
  evidence: array<string>,
  before: context,
  after: context,
}

type buildMismatch = {heading: string, details: string}

type labels = {
  title: string,
  openFile: string,
  cancel: string,
  jump: string,
  time: string,
  display: string,
  retention: string,
  noContext: string,
}

let outline = "inline-flex min-h-8 items-center gap-2 rounded-md border px-3 py-1 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring"

module Guidance = {
  @react.component
  let make = (~rows: array<row>, ~labels: labels) => {
    let (expanded, setExpanded) = React.useState(() => None)
    <>
      <p className="text-xs text-muted-foreground"> {React.string(labels.retention)} </p>
      <table className="w-full table-fixed text-left text-xs">
        <thead>
          <tr>
            <th className="w-24 p-2"> {React.string(labels.time)} </th>
            <th className="p-2"> {React.string(labels.display)} </th>
          </tr>
        </thead>
        <tbody>
          {rows
          ->Array.map(row => {
            let expandedRow = expanded == Some(row.id)
            <React.Fragment key={Int.toString(row.id)}>
              <tr className="border-t align-top">
                <td className="p-2 tabular-nums"> {React.string(row.time)} </td>
                <td className="p-1">
                  <button
                    type_="button"
                    className="flex min-h-8 w-full items-center justify-between gap-2 rounded-md px-1 text-left text-sm whitespace-normal outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring"
                    ariaExpanded=expandedRow
                    onClick={_ =>
                      setExpanded(current => current == Some(row.id) ? None : Some(row.id))}
                  >
                    <span className="min-w-0 wrap-break-word"> {React.string(row.display)} </span>
                    <span
                      ariaHidden=true
                      className={expandedRow
                        ? "size-2 shrink-0 rotate-[225deg] border-r border-b"
                        : "size-2 shrink-0 rotate-45 border-r border-b"}
                    />
                  </button>
                </td>
              </tr>
              {if expandedRow {
                <tr className="bg-muted/50">
                  <td colSpan=2 className="space-y-1 p-3">
                    <p> {React.string(row.detail)} </p>
                    <p className="wrap-break-word"> {React.string(row.speech)} </p>
                  </td>
                </tr>
              } else {
                React.null
              }}
            </React.Fragment>
          })
          ->React.array}
        </tbody>
      </table>
    </>
  }
}

module Context = {
  @react.component
  let make = (~context: context, ~empty: string) => <>
    <h4 className="text-xs font-medium text-muted-foreground"> {React.string(context.heading)} </h4>
    <ul className="text-xs">
      {if context.rows->Array.length == 0 {
        <li className="text-muted-foreground"> {React.string(empty)} </li>
      } else {
        context.rows
        ->Array.mapWithIndex((row, index) =>
          <li key={Int.toString(index)} className="wrap-break-word"> {React.string(row)} </li>
        )
        ->React.array
      }}
    </ul>
  </>
}

@react.component
let make = (
  ~labels: labels,
  ~fileInput: BaseTabs.element,
  ~recorder: BaseTabs.element,
  ~playback: option<BaseTabs.element>,
  ~openFile: unit => unit,
  ~cancel: unit => unit,
  ~running: bool,
  ~invalid: bool,
  ~status: string,
  ~fileName: string,
  ~description: option<string>,
  ~summary: option<string>,
  ~mismatch: option<buildMismatch>,
  ~rows: array<row>,
  ~request: int,
  ~problem: option<problem>,
  ~fileIcon: BaseTabs.element,
  ~problemIcon: BaseTabs.element,
) => {
  let problemHeading = React.useRef(Nullable.null)
  <section className="space-y-4 text-sm" ariaLabelledby="replay-inspection-title">
    <div className="flex flex-wrap items-center justify-between gap-2">
      <h2 id="replay-inspection-title" className="font-semibold"> {React.string(labels.title)} </h2>
      <button
        type_="button"
        className="inline-flex min-h-9 items-center gap-2 rounded-md bg-primary px-3 text-sm font-medium text-primary-foreground outline-none hover:bg-primary/90 focus-visible:ring-2 focus-visible:ring-ring"
        onClick={_ => openFile()}
      >
        {fileIcon}
        {React.string(labels.openFile)}
      </button>
      {fileInput}
    </div>
    {recorder}
    <div className="space-y-2">
      {fileName == ""
        ? React.null
        : <h3 className="break-all font-medium"> {React.string(fileName)} </h3>}
      {switch mismatch {
      | None => React.null
      | Some(build) =>
        <div role="note" className="max-w-prose">
          <BaseAccordion.Root>
            <BaseAccordion.Item value="build">
              <BaseAccordion.Header render={<h4 />}>
                <BaseAccordion.Trigger
                  className="rounded-md py-1 text-sm text-muted-foreground outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring"
                >
                  {React.string(build.heading)}
                </BaseAccordion.Trigger>
              </BaseAccordion.Header>
              <BaseAccordion.Panel className="pb-2">
                <p className="break-all"> {React.string(build.details)} </p>
              </BaseAccordion.Panel>
            </BaseAccordion.Item>
          </BaseAccordion.Root>
        </div>
      }}
      <div className="flex flex-wrap items-center gap-2">
        <p
          role="status"
          className={invalid ? "max-w-prose text-destructive" : "max-w-prose text-muted-foreground"}
        >
          {React.string(status)}
        </p>
        {running
          ? <button type_="button" className=outline onClick={_ => cancel()}>
              {React.string(labels.cancel)}
            </button>
          : React.null}
      </div>
      {switch summary {
      | Some(text) => <p className="tabular-nums"> {React.string(text)} </p>
      | None => React.null
      }}
      {if problem->Option.isSome {
        <button
          type_="button"
          className=outline
          onClick={_ => problemHeading.current->Nullable.toOption->Option.forEach(focus)}
        >
          {problemIcon}
          {React.string(labels.jump)}
        </button>
      } else {
        React.null
      }}
    </div>
    {switch description {
    | Some(text) => <p className="max-w-prose text-muted-foreground"> {React.string(text)} </p>
    | None => React.null
    }}
    {playback->Option.getOr(React.null)}
    {rows->Array.length > 0 ? <Guidance key={Int.toString(request)} rows labels /> : React.null}
    {switch problem {
    | None => React.null
    | Some(issue) =>
      <section className="space-y-2 border-t pt-3" ariaLabelledby="replay-first-problem">
        <h3
          id="replay-first-problem"
          className="font-semibold"
          tabIndex={-1}
          ref={ReactDOM.Ref.domRef(problemHeading)}
        >
          {React.string(issue.heading)}
        </h3>
        {issue.evidence
        ->Array.mapWithIndex((line, index) =>
          <p key={Int.toString(index)} className="wrap-break-word"> {React.string(line)} </p>
        )
        ->React.array}
        <Context context={issue.before} empty={labels.noContext} />
        <Context context={issue.after} empty={labels.noContext} />
      </section>
    }}
  </section>
}
