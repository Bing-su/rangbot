module Canvas = OverlayCanvas
module Clock = OverlayClock

type frame = OverlayPreview.frame
type canvas = OverlayPreview.canvas
type renderClock = {renderAtMs: float, timeOffsetMs: float}
type timingOptions = {fps?: float}
type preview = {
  mutable latest: option<frame>,
  mutable closed: bool,
  mutable ready: bool,
  mutable rendering: bool,
  mutable animation: int,
  mutable deadline: option<float>,
}
@get external options: frame => option<timingOptions> = "timelineOptions"
@val @scope("Object") external withClock: (dict<unit>, frame, renderClock) => frame = "assign"
@val external requestFrame: (float => unit) => int = "requestAnimationFrame"
@val external cancelFrame: int => unit = "cancelAnimationFrame"
let dimensions = canvas => {
  let canvas = Canvas.drawingCanvas(canvas)
  (Canvas.width(canvas), Canvas.height(canvas))
}

let display = (target, scratch) =>
  switch Canvas.context2d(target)->Nullable.toOption {
  | None => JsError.throwWithMessage("Canvas is unavailable")
  | Some(context) =>
    let (width, height) = dimensions(scratch)
    if dimensions(target) != (width, height) {
      Canvas.sizeWidth(target, width)
      Canvas.sizeHeight(target, height)
    }
    Canvas.clear(context, 0.0, 0.0, width, height)
    Canvas.copy(context, scratch, 0.0, 0.0)
  }

let clear = target =>
  Canvas.context2d(target)
  ->Nullable.toOption
  ->Option.forEach(context => {
    let (width, height) = dimensions(target)
    Canvas.clear(context, 0.0, 0.0, width, height)
  })

let playing = frame => Clock.playback(frame)->Option.mapOr(false, playback => playback.playing)

let stillCurrent = (preview, frame) =>
  !preview.closed && preview.latest->Option.mapOr(false, latest => latest === frame)

let paint = async (preview, selected, target, scratch, onFailure, frame, now) => {
  let current = () => stillCurrent(preview, frame)
  try {
    let renderFrame = withClock(
      Dict.make(),
      frame,
      {renderAtMs: now, timeOffsetMs: Clock.playbackOffset(frame, now)},
    )
    let assetFailed = await OverlayRenderRequest.draw(
      scratch,
      renderFrame,
      selected,
      {current: current},
    )
    if current() {
      display(target, scratch)
      onFailure(assetFailed)
    }
  } catch {
  | _ =>
    if current() {
      clear(target)
      onFailure(true)
    }
  }
}

let readyToPaint = (preview, frame, now) =>
  if playing(frame) {
    let fps = frame->options->Option.flatMap(options => options.fps)->Option.getOr(60.0)
    switch Clock.previewDeadline(now, fps, preview.deadline) {
    | None => false
    | Some(next) =>
      preview.deadline = Some(next)
      true
    }
  } else {
    preview.deadline = None
    true
  }

let openPainter = (target: canvas, selected, onFailure): OverlayPreview.painter => {
  let target = Canvas.previewCanvas(target)
  let scratch = Canvas.createCanvas()
  let preview = {
    latest: None,
    closed: false,
    ready: false,
    rendering: false,
    animation: 0,
    deadline: None,
  }
  let rec schedule = () => {
    if !preview.closed && preview.ready && !preview.rendering && preview.animation == 0 {
      preview.animation = requestFrame(now => {
        preview.animation = 0
        render(now)
        ->Promise.catch(_ => {
          if !preview.closed {
            onFailure(true)
          }
          Promise.resolve()
        })
        ->Promise.ignore
      })
    }
  }
  and render = now => {
    switch preview.latest {
    | None => Promise.resolve()
    | Some(frame) if !readyToPaint(preview, frame, now) =>
      schedule()
      Promise.resolve()
    | Some(frame) =>
      preview.rendering = true
      paint(preview, selected, target, scratch, onFailure, frame, now)->Promise.finally(() => {
        preview.rendering = false
        let changedWhilePainting = !stillCurrent(preview, frame)
        if (
          !preview.closed &&
          (changedWhilePainting || (selected == OverlayPreview.Timeline && playing(frame)))
        ) {
          schedule()
        }
      })
    }
  }

  BrowserTask.yieldToBrowser()
  ->Promise.thenResolve(() => {
    preview.ready = true
    schedule()
  })
  ->Promise.catch(_ => {
    preview.ready = true
    if !preview.closed {
      onFailure(true)
    }
    Promise.resolve()
  })
  ->Promise.ignore

  {
    update: frame => {
      preview.latest = Some(frame)
      schedule()
    },
    close: () => {
      preview.closed = true
      cancelFrame(preview.animation)
    },
  }
}
