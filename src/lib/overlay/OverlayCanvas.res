type context = WrapText.context

type canvas
type image
type element

type iconLoader = (CombatIcon.id, string) => promise<option<image>>

@new external createImage: unit => image = "Image"
@set external imageSource: (image, string) => unit = "src"
@send external decodeImage: image => promise<unit> = "decode"

external drawingCanvas: element => canvas = "%identity"
external previewCanvas: OverlayPreview.canvas => element = "%identity"
@val @scope("document") external createCanvas: @as("canvas") _ => element = "createElement"
@send external surfaceContext: (canvas, @as("2d") _) => Null.t<context> = "getContext"
@send external context2d: (element, @as("2d") _) => Nullable.t<context> = "getContext"
@get external width: canvas => float = "width"
@get external height: canvas => float = "height"
@set external sizeWidth: (element, float) => unit = "width"
@set external sizeHeight: (element, float) => unit = "height"

@set external fillStyle: (context, string) => unit = "fillStyle"
@set external strokeStyle: (context, string) => unit = "strokeStyle"
@set external font: (context, string) => unit = "font"
@set external textAlign: (context, string) => unit = "textAlign"
@set external textBaseline: (context, string) => unit = "textBaseline"
@set external lineWidth: (context, float) => unit = "lineWidth"
@set external lineJoin: (context, string) => unit = "lineJoin"
@set external lineCap: (context, string) => unit = "lineCap"
@set external alpha: (context, float) => unit = "globalAlpha"
@set external composite: (context, string) => unit = "globalCompositeOperation"
@get external getAlpha: context => float = "globalAlpha"

@send external text: (context, string, float, float) => unit = "fillText"
@send external fittedText: (context, string, float, float, float) => unit = "fillText"
@send external strokeRect: (context, float, float, float, float) => unit = "strokeRect"
@send external translate: (context, float, float) => unit = "translate"
@send external strokeText: (context, string, float, float) => unit = "strokeText"
@send external strokeFittedText: (context, string, float, float, float) => unit = "strokeText"
@send external roundRect: (context, float, float, float, float, float) => unit = "roundRect"
@send external rect: (context, float, float, float, float) => unit = "fillRect"
@send external arc: (context, float, float, float, float, float) => unit = "arc"
@send external move: (context, float, float) => unit = "moveTo"
@send external line: (context, float, float) => unit = "lineTo"
@send external beginPath: context => unit = "beginPath"
@send external closePath: context => unit = "closePath"
@send external fill: context => unit = "fill"
@send external stroke: context => unit = "stroke"
@send external image: (context, image, float, float, float, float) => unit = "drawImage"
@send external paintLayer: (context, element, float, float, float, float) => unit = "drawImage"
@send external save: context => unit = "save"
@send external restore: context => unit = "restore"
@send external scale: (context, float, float) => unit = "scale"
@send external clear: (context, float, float, float, float) => unit = "clearRect"
@send external copy: (context, element, float, float) => unit = "drawImage"

type readback = {willReadFrequently: bool}
@send external readContext: (canvas, @as("2d") _, readback) => Null.t<context> = "getContext"
@set external setWidth: (canvas, float) => unit = "width"
@set external setHeight: (canvas, float) => unit = "height"
@send external resetTransform: context => unit = "resetTransform"

let measureContext = canvas => readContext(canvas, {willReadFrequently: true})->Null.toOption

// Shared RGBA transport reads pixels every frame, so resize the backing store only when needed.
let canvasContext = (canvas, logicalWidth, logicalHeight, scaleFactor) => {
  let pixelsWide = Math.round(logicalWidth *. scaleFactor)
  let pixelsHigh = Math.max(1.0, Math.round(logicalHeight *. scaleFactor))
  if width(canvas) != pixelsWide {
    setWidth(canvas, pixelsWide)
  }
  if height(canvas) != pixelsHigh {
    setHeight(canvas, pixelsHigh)
  }
  switch measureContext(canvas) {
  | None => JsError.throwWithMessage("Canvas is unavailable")
  | Some(context) =>
    resetTransform(context)
    clear(context, 0.0, 0.0, width(canvas), height(canvas))
    scale(context, scaleFactor, scaleFactor)
    context
  }
}

let layers = WeakMap.make()

let paintContent = (canvas, target, scale, opacity, paint) => {
  if opacity == 100.0 {
    paint(target)
  } else if opacity != 0.0 {
    let layer = switch layers->WeakMap.get(canvas) {
    | Some(layer) => layer
    | None =>
      let layer = createCanvas()
      layers->WeakMap.set(canvas, layer)->WeakMap.ignore
      layer
    }
    let width = width(canvas) /. scale
    let height = height(canvas) /. scale
    // Composite the whole layer once to keep overlapping outlines and bars equally opaque.
    paint(canvasContext(drawingCanvas(layer), width, height, scale))
    alpha(target, opacity /. 100.0)
    paintLayer(target, layer, 0.0, 0.0, width, height)
    alpha(target, 1.0)
  }
}
