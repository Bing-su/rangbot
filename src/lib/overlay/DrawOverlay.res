// Standalone previews load the same canvas typefaces as the application.
%%raw(`
import "@fontsource-variable/inter";
import "./overlay-font.css";
`)

module Canvas = OverlayCanvas

type options = {
  viewport: option<OverlayTimelineLayout.timelineViewport>,
  current: unit => bool,
}

@get external positioning: OverlayPreview.frame => option<bool> = "positioning"

let paintPositioning = canvas => {
  switch Canvas.surfaceContext(canvas)->Null.toOption {
  | None => JsError.throwWithMessage("Canvas is unavailable")
  | Some(context) =>
    // The native window can receive drag and resize input only on nontransparent pixels.
    Canvas.resetTransform(context)
    Canvas.composite(context, "destination-over")
    Canvas.fillStyle(context, "rgba(40,55,65,0.16)")
    Canvas.rect(context, 0.0, 0.0, Canvas.width(canvas), Canvas.height(canvas))
    Canvas.composite(context, "source-over")
    Canvas.strokeStyle(context, "#227a83")
    Canvas.lineWidth(context, 2.0)
    Canvas.strokeRect(context, 1.0, 1.0, Canvas.width(canvas) -. 2.0, Canvas.height(canvas) -. 2.0)
  }
}

// Preview and live output share both surface renderers.
let render = async (canvas, frame, loadIcon: Canvas.iconLoader, surface, options) => {
  let failed = switch surface {
  | OverlayPreview.Timeline =>
    let viewport = options->Option.flatMap(options => options.viewport)
    let current = options->Option.map(options => options.current)
    await DrawTimeline.drawTimeline(canvas, frame, loadIcon, viewport, current)
  | OverlayPreview.Alerts => await DrawAlerts.drawAlerts(canvas, frame, loadIcon)
  }
  if positioning(frame) == Some(true) {
    paintPositioning(canvas)
  }
  failed
}

type fontSet
type fontFace
@val @scope("document") external fonts: fontSet = "fonts"
@send external load: (fontSet, string) => promise<array<fontFace>> = "load"

let fontsReady = ref(None)

let prepareOverlayFonts = async () => {
  let ready = switch fontsReady.contents {
  | Some(ready) => ready
  | None =>
    let ready =
      [
        "600 14px \"Inter Variable\"",
        "600 14px \"Inter Tabular\"",
        "700 14px \"Inter Variable\"",
        "700 14px \"Inter Tabular\"",
      ]
      ->Array.map(font => load(fonts, font))
      ->Promise.allSettled
    fontsReady := Some(ready)
    ready
  }
  let _ = await ready
}

type renderer = (
  Canvas.canvas,
  OverlayPreview.frame,
  option<OverlayPreview.surface>,
  option<options>,
) => promise<bool>

let createOverlayRenderer = (loadIcon): renderer =>
  (canvas, frame, surface, options) =>
    render(canvas, frame, loadIcon, surface->Option.getOr(OverlayPreview.Timeline), options)

let renderOverlay = createOverlayRenderer(OverlayIcons.loadIcon)

let drawOverlay: renderer = async (canvas, frame, surface, options) => {
  await prepareOverlayFonts()
  await renderOverlay(canvas, frame, surface, options)
}
