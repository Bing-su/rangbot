@val @scope("Math")
external floor: float => float = "floor"

let positionAt = (startPosition, startWallTime, now, endPosition) =>
  min(endPosition, startPosition +. floor(now -. startWallTime))

let delayUntilInput = (position, nextInput) => max(1.0, min(100.0, nextInput -. position))

let whole = (milliseconds, unitMs) => floor(milliseconds /. unitMs)

let formatTime = milliseconds => {
  let minutes = whole(milliseconds, 60_000.0)
  let seconds = whole(milliseconds -. minutes *. 60_000.0, 1000.0)
  let tenths = whole(milliseconds -. minutes *. 60_000.0 -. seconds *. 1000.0, 100.0)
  let pad = value => value->Float.toString->String.padStart(2, "0")
  pad(minutes) ++ ":" ++ pad(seconds) ++ "." ++ Float.toString(tenths)
}

module Button = {
  @module("@base-ui/react/button") @react.component
  external make: (
    ~disabled: bool=?,
    ~className: string,
    ~onClick: unit => unit,
    ~children: React.element,
  ) => React.element = "Button"
}

type labels = {
  title: string,
  toggle: string,
  restart: string,
  position: string,
}

@react.component
let make = (
  ~labels: labels,
  ~startMs: float,
  ~endMs: float,
  ~firstTimelineMs: float,
  ~position: float,
  ~seek: float => unit,
  ~toggle: unit => unit,
  ~restartIcon: BaseTabs.element,
  ~toggleIcon: BaseTabs.element,
  ~preview: BaseTabs.element,
) => {
  let buttonClass = "inline-flex min-h-8 items-center gap-2 rounded-md border px-3 text-xs font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"

  <section ariaLabelledby="replay-timeline-title" className="min-w-0 space-y-3 border-y py-3">
    <h3 id="replay-timeline-title" className="font-semibold"> {React.string(labels.title)} </h3>
    <div className="flex flex-wrap items-center gap-2">
      <Button disabled={firstTimelineMs >= endMs} className=buttonClass onClick=toggle>
        {toggleIcon}
        {React.string(labels.toggle)}
      </Button>
      <Button className=buttonClass onClick={() => seek(firstTimelineMs)}>
        {restartIcon}
        {React.string(labels.restart)}
      </Button>
      <span className="text-muted-foreground tabular-nums">
        {React.string(formatTime(position) ++ " / " ++ formatTime(endMs))}
      </span>
    </div>
    {if startMs < endMs {
      <BaseSlider min=startMs max=endMs value=position label={labels.position} onValueChange=seek />
    } else {
      React.null
    }}
    {preview}
  </section>
}
