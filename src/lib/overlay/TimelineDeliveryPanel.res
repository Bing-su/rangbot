type signal = TimelineDelivery.signal
type controller

@new external createController: unit => controller = "AbortController"
@get external signal: controller => signal = "signal"
@get external aborted: signal => bool = "aborted"
@send external abort: controller => unit = "abort"

type formatter
type numberOptions = {maximumFractionDigits: int}

@scope("Intl") @new
external formatter: (string, numberOptions) => formatter = "NumberFormat"
@send external format: (formatter, float) => string = "format"

type resultFields = {
  width: float,
  height: float,
  frames: string,
  fps: string,
  duration: string,
  gap: string,
  interval: string,
  copy: string,
  ack: string,
}

let describe = (translate, language, result: TimelineDelivery.delivery) => {
  let numbers = formatter(language, {maximumFractionDigits: 1})
  translate(
    "overlay.delivery.result",
    {
      width: result.width,
      height: result.height,
      frames: format(numbers, Int.toFloat(result.frames)),
      fps: format(numbers, result.fps),
      duration: format(numbers, result.durationMs /. 1000.0),
      gap: format(numbers, result.maxGapMs),
      interval: format(numbers, result.intervalP95),
      copy: format(numbers, result.copyP95),
      ack: format(numbers, result.acknowledgementP95),
    },
  )
}

module Button = {
  @module("@base-ui/react/button") @react.component
  external make: (
    ~disabled: bool,
    ~className: string,
    ~onClick: unit => unit,
    ~children: React.element,
  ) => React.element = "Button"
}

type measurement = Idle | Running | Empty | Complete(TimelineDelivery.delivery)

@react.component
let make = (
  ~measure: signal => promise<option<TimelineDelivery.delivery>>,
  ~label: string => string,
  ~translate: (string, resultFields) => string,
  ~language: string,
  ~icon: BaseTabs.element,
) => {
  let lifetime = React.useRef(None)
  let (status, setStatus) = React.useState(() => Idle)
  React.useLayoutEffect0(() => {
    let controller = createController()
    lifetime.current = Some(controller)
    Some(
      () => {
        lifetime.current = None
        controller->abort
      },
    )
  })
  let run = async controller => {
    setStatus(_ => Running)
    let current = controller->signal
    let measured = await measure(current)
    if !(current->aborted) {
      setStatus(_ =>
        switch measured {
        | Some(result) => Complete(result)
        | None => Empty
        }
      )
    }
  }

  <section ariaLabel={label("overlay.delivery.title")} className="space-y-2 border-t pt-3 text-sm">
    <Button
      className="inline-flex min-h-8 items-center gap-2 rounded-md border px-3 text-xs font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
      disabled={status == Running}
      onClick={() => lifetime.current->Option.forEach(controller => run(controller)->ignore)}
    >
      {icon}
      {React.string(label("overlay.delivery.measure"))}
    </Button>
    <p className="text-xs text-muted-foreground" role="status">
      {React.string(
        switch status {
        | Idle => label("overlay.delivery.idle")
        | Running => label("overlay.delivery.running")
        | Empty => label("overlay.delivery.empty")
        | Complete(result) => describe(translate, language, result)
        },
      )}
    </p>
  </section>
}
