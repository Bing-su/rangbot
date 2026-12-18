type label = {text: string, color: string}
type placement = {text: string, x: float, y: float, maxWidth: option<float>}
type rectangle = {x: float, y: float, width: float, height: float, color: string}
type recording = {
  canvas: OverlayCanvas.canvas,
  labels: array<label>,
  positions: array<placement>,
  images: ref<int>,
  backgrounds: array<(float, float, float, float, float)>,
  alignments: array<string>,
  fonts: array<string>,
  rectangles: array<rectangle>,
  measure: array<string>,
}
type iconLoader = OverlayCanvas.iconLoader
type result = {width: float}

@get external style: unknown => string = "fillStyle"
@get external alignment: unknown => string = "textAlign"
@get external font: unknown => string = "font"
external canvas: 'stub => OverlayCanvas.canvas = "%identity"
external image: {"complete": bool} => OverlayCanvas.image = "%identity"
let decoded = image({"complete": true})
let loaded = []
let failedOnce = ref(false)
let loadIcon: iconLoader = async (id, color) => {
  loaded->Array.push((id, color))->ignore
  if failedOnce.contents {
    failedOnce := false
    None
  } else {
    Some(decoded)
  }
}
let renderer = DrawOverlay.createOverlayRenderer(loadIcon)
let draw = (target, scene, ~surface=?, ~viewport=?, ()) =>
  renderer(
    target,
    OverlayFixture.preview(scene),
    surface,
    viewport->Option.map(viewport => {
      {DrawOverlay.viewport: Some(viewport), current: () => true}
    }),
  )
let defaultMeasure = (text, _) => Int.toFloat(text->String.length) *. 8.0

let create = (~textWidth=defaultMeasure, ()): recording => {
  let labels = []
  let positions = []
  let backgrounds = []
  let alignments = []
  let fonts = []
  let rectangles = []
  let measure = []
  let images = ref(0)
  let live = ref(Replay.raw(dict{}))
  let fill = (text, x, y, maxWidth) => {
    let context = live.contents
    labels->Array.push({text, color: style(context)})->ignore
    positions->Array.push({text, x, y, maxWidth})->ignore
    alignments->Array.push(alignment(context))->ignore
    fonts->Array.push(font(context))->ignore
  }
  let rect = (x, y, width, height) =>
    rectangles->Array.push({x, y, width, height, color: style(live.contents)})->ignore
  let measureText = text => {
    measure->Array.push(text)->ignore
    {width: textWidth(text, font(live.contents))}
  }
  let roundRect = (x, y, width, height, radius) =>
    backgrounds->Array.push((x, y, width, height, radius))->ignore
  let nothing = () => ()
  let context = {
    "fillStyle": "",
    "textAlign": "left",
    "textBaseline": "alphabetic",
    "font": "",
    "globalAlpha": 1.0,
    "globalCompositeOperation": "source-over",
    "lineCap": "butt",
    "lineJoin": "miter",
    "lineWidth": 1.0,
    "strokeStyle": "",
    "clearRect": nothing,
    "fillRect": rect,
    "resetTransform": nothing,
    "scale": nothing,
    "save": nothing,
    "restore": nothing,
    "translate": nothing,
    "beginPath": nothing,
    "closePath": nothing,
    "moveTo": nothing,
    "lineTo": nothing,
    "arc": nothing,
    "roundRect": roundRect,
    "fill": nothing,
    "stroke": nothing,
    "strokeText": nothing,
    "strokeRect": nothing,
    "drawImage": () => images := images.contents + 1,
    "fillText": fill,
    "measureText": measureText,
  }
  live := Replay.raw(context)
  let canvas = canvas({"width": 0.0, "height": 0.0, "getContext": () => context})
  {canvas, labels, positions, images, backgrounds, alignments, fonts, rectangles, measure}
}
