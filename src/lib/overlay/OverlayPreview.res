type frame

type canvas

external asCanvas: Dom.element => canvas = "%identity"

type surface = | @as("timeline") Timeline | @as("alerts") Alerts

type appearance

type playback = {sampledAtMs: float, positionMs: float, playing: bool}
type sampledFrame = {timelineKey: option<string>, playback: playback}

@get external timelineKey: frame => option<string> = "timelineKey"
@val @scope("Object")
external copyFrame: (dict<unit>, frame, sampledFrame) => frame = "assign"

let withPlayback = (frame, prefix, playback) =>
  copyFrame(
    Dict.make(),
    frame,
    {
      timelineKey: frame->timelineKey->Option.map(key => prefix ++ key),
      playback,
    },
  )

type geometry = {width: float}
type geometryBySurface = {timeline: geometry, alerts: geometry}

@get external surfaceSizes: frame => geometryBySurface = "surfaceSizes"

let width = (frame, surface) => {
  let sizes = surfaceSizes(frame)
  switch surface {
  | Timeline => sizes.timeline.width
  | Alerts => sizes.alerts.width
  }
}

type painter = {
  update: frame => unit,
  close: unit => unit,
}

@react.component
let make = (
  ~presentation: frame,
  ~surface: surface,
  ~width: float,
  ~label,
  ~errorText,
  ~openPainter,
) => {
  let element = React.useRef(Nullable.null)
  let painter = React.useRef(None)
  let (failed, setFailed) = React.useState(() => false)

  React.useLayoutEffect2(() =>
    switch element.current->Nullable.toOption {
    | None => None
    | Some(canvas) =>
      let active = openPainter(asCanvas(canvas), surface, value => setFailed(_ => value))
      painter.current = Some(active)
      Some(
        () => {
          painter.current = None
          active.close()
        },
      )
    }
  , (surface, openPainter))

  React.useLayoutEffect3(() => {
    painter.current->Option.forEach(active => active.update(presentation))
    None
  }, (surface, openPainter, presentation))

  <>
    <div role="img" ariaLabel=label className="max-h-[28rem] overflow-auto">
      <canvas
        ref={ReactDOM.Ref.domRef(element)}
        ariaHidden=true
        style={ReactDOMStyle._dictToStyle(dict{"width": Float.toString(width) ++ "px"})}
        className="h-auto max-w-full rounded-md bg-slate-300"
      />
    </div>
    {if failed {
      <p role="status"> {React.string(errorText)} </p>
    } else {
      React.null
    }}
  </>
}
