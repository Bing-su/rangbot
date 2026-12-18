type signal = ReplayExport.signal
type lifetime
@new external createLifetime: unit => lifetime = "AbortController"
@get external signal: lifetime => signal = "signal"
@get external aborted: signal => bool = "aborted"
@send external abort: lifetime => unit = "abort"

type recording = {status: string, bytes: int}

type labels = {
  title: string,
  arm: string,
  stop: string,
  save: string,
  discard: string,
  file: string,
  privacy: string,
  details: string,
  description: string,
  saving: string,
  failed: string,
}

module Button = {
  @module("@base-ui/react/button") @react.component
  external make: (
    ~disabled: bool=?,
    ~render: React.element,
    ~className: string,
    ~onClick: unit => unit,
    ~children: React.element,
  ) => React.element = "Button"
}

let outline = "inline-flex min-h-9 max-w-full items-center gap-2 rounded-md border px-3 py-2 text-left text-sm font-medium whitespace-normal outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"

type exportStatus = Idle | Saving | Failed

@react.component
let make = (
  ~subscribe,
  ~getSnapshot: unit => recording,
  ~arm: unit => unit,
  ~stop: unit => unit,
  ~discard: unit => unit,
  ~save: signal => promise<unit>,
  ~labels: labels,
  ~statusLabel: string => string,
  ~formatBytes: int => string,
  ~radio: BaseTabs.element,
  ~download: BaseTabs.element,
  ~file: BaseTabs.element,
) => {
  let recording = React.useSyncExternalStore(~subscribe, ~getSnapshot)
  let (status, setStatus) = React.useState(() => Idle)
  let lifetime = React.useRef(None)
  React.useLayoutEffect0(() => {
    let controller = createLifetime()
    lifetime.current = Some(controller)
    Some(
      () => {
        lifetime.current = None
        controller->abort
      },
    )
  })
  let startExport = async controller => {
    let current = controller->signal
    setStatus(_ => Saving)
    try {
      await save(current)
      if !(current->aborted) {
        setStatus(_ => Idle)
      }
    } catch {
    | _ =>
      if !(current->aborted) {
        setStatus(_ => Failed)
      }
    }
  }
  let onSave = () => lifetime.current->Option.forEach(controller => startExport(controller)->ignore)
  let active = recording.status == "armed" || recording.status == "recording"
  let hasBytes = recording.bytes > 0
  <section className="space-y-2 border-b pb-3" ariaLabel={labels.title}>
    <div className="flex flex-wrap gap-2">
      <Button disabled=active render={<button type_="button" />} className=outline onClick=arm>
        {radio}
        {React.string(labels.arm)}
      </Button>
      {if active {
        <Button render={<button type_="button" />} className=outline onClick=stop>
          {React.string(labels.stop)}
        </Button>
      } else {
        React.null
      }}
      <Button
        disabled={status == Saving || !hasBytes}
        render={<button type_="button" ariaDescribedby="replay-raw-warning" />}
        className=outline
        onClick=onSave
      >
        {download}
        {React.string(labels.save)}
      </Button>
      {if active || hasBytes {
        <Button
          disabled={status == Saving}
          render={<button type_="button" />}
          className="min-h-9 rounded-md px-3 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
          onClick=discard
        >
          {React.string(labels.discard)}
        </Button>
      } else {
        React.null
      }}
    </div>
    <p role="status"> {React.string(statusLabel(recording.status))} </p>
    {if hasBytes {
      <p className="flex items-center gap-1.5 text-xs text-muted-foreground tabular-nums">
        {file}
        <span className="sr-only"> {React.string(labels.file)} </span>
        {React.string(formatBytes(recording.bytes) ++ " B")}
      </p>
    } else {
      React.null
    }}
    <p
      id="replay-raw-warning"
      className={hasBytes ? "max-w-prose text-xs text-muted-foreground" : "sr-only"}
    >
      {React.string(labels.privacy)}
    </p>
    <div className="max-w-prose text-muted-foreground">
      <BaseAccordion.Root>
        <BaseAccordion.Item value="recording">
          <BaseAccordion.Header render={<h3 />}>
            <BaseAccordion.Trigger
              className="rounded-md py-1 text-sm font-medium outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring"
            >
              {React.string(labels.details)}
            </BaseAccordion.Trigger>
          </BaseAccordion.Header>
          <BaseAccordion.Panel className="space-y-2 pb-1">
            <p> {React.string(labels.description)} </p>
            {hasBytes ? React.null : <p> {React.string(labels.privacy)} </p>}
          </BaseAccordion.Panel>
        </BaseAccordion.Item>
      </BaseAccordion.Root>
    </div>
    {switch status {
    | Idle => React.null
    | Saving => <p role="status"> {React.string(labels.saving)} </p>
    | Failed => <p role="alert" className="text-destructive"> {React.string(labels.failed)} </p>
    }}
  </section>
}
