open BrowserTest
base(BrowserServers.sourceUrl)

type context
type imageData
type pixels
type sample = {x: float, y: float, width: float, height: float}
type read = {relative: bool, samples: array<sample>}
@get external width: node => float = "width"
@send external readContext: (node, @as("2d") _) => context = "getContext"
@send external imageData: (context, float, float, float, float) => imageData = "getImageData"
@get external pixels: imageData => pixels = "data"
@send external anyPixel: (array<int>, (int, int) => bool) => bool = "some"
@val @scope("Array") external bytes: pixels => array<int> = "from"

let pixel = (x, y): sample => {x, y, width: 1.0, height: 1.0}
let readPixels = (node, input) => {
  let context = readContext(node)
  let scale = input.relative ? width(node) /. 112.0 : 1.0
  input.samples->Array.map(({x, y, width, height}) =>
    bytes(pixels(imageData(context, x *. scale, y *. scale, width, height)))
  )
}
let read = (canvas, ~relative=false, samples) =>
  Locator.evaluateWith(canvas, readPixels, {relative, samples})
let arena = "/tests/browser/arena.html"
let canvas = page => Page.locate(page, "canvas")
let safe = [134, 212, 187, 255]
let danger = [239, 68, 68, 255]
let floor = [37, 55, 62, 255]
let transparent = [0, 0, 0, 0]
let direction = "Move to the northeast cell"
let failedImage = "Instruction image failed"

verify(
  "draws a sector across zero degrees alongside a safe marker",
  withPage(async page => {
    await Page.goto(page, arena ++ "?sector=1")
    await Page.text(page, "Avoid the upper sector; move down")->Expect.target->Expect.visible
    await Expect.poll(() =>
      read(canvas(page), [pixel(56.0, 30.0), pixel(56.0, 90.0), pixel(25.0, 56.0)])
    )->Expect.pollEqual([danger, safe, transparent])
  }),
)

verify(
  "shows the text equivalent and highlights the northeast cell",
  withPage(async page => {
    await Page.goto(page, arena)
    let canvas = canvas(page)
    let pixels = await read(canvas, ~relative=true, [pixel(78.0, 30.0), pixel(30.0, 30.0)])
    await Page.text(page, direction)->Expect.target->Expect.visible
    await canvas->Expect.target->Expect.attribute("aria-hidden", "true")
    Expect.equal(pixels, [safe, floor])
  }),
)

let rotatedPixels = node => {
  let context = readContext(node)
  let scale = width(node) /. 112.0
  let at = (x, y) => bytes(pixels(imageData(context, x *. scale, y *. scale, 1.0, 1.0)))
  let edge = bytes(pixels(imageData(context, 96.0 *. scale, 0.0, 16.0 *. scale, 112.0 *. scale)))
  let opaque = edge->anyPixel((value, index) => mod(index, 4) == 3 && value > 0)
  (at(78.0, 78.0), at(78.0, 30.0), opaque)
}

verify(
  "renders northeast correctly when north points right",
  withPage(async page => {
    await Page.goto(page, arena ++ "?orientation=right")
    Expect.equal(await Locator.evaluate(canvas(page), rotatedPixels), (safe, floor, true))
    await Page.text(page, direction)->Expect.target->Expect.visible
  }),
)

[("3×3 grid", "orientation=right"), ("arena scene", "orientation=right&scene=1")]->Array.forEach(((
  kind,
  query,
)) => {
  verify(
    `marks the right edge with N in the rotated ${kind}`,
    withPage(async page => {
      await Page.init(page, CanvasObservations.install)
      await Page.goto(page, arena ++ "?" ++ query)
      await Expect.poll(
        () => Page.evaluate(page, CanvasObservations.labels),
      )->Expect.pollContainsEqual(("N", 104, 56))
    }),
  )
})

type event
type pixelRatio = {configurable: bool, value: int}
@val @scope("Object")
external setRatio: ('global, @as("devicePixelRatio") _, pixelRatio) => unit = "defineProperty"
@val external global: 'global = "globalThis"
@val external dispatch: event => bool = "dispatchEvent"
@new external event: string => event = "Event"
let resize = () => {
  setRatio(global, {configurable: true, value: 2})
  dispatch(event("resize"))->ignore
}

verify(
  "redraws for a changed display scale",
  withPage(async page => {
    await Page.goto(page, arena)
    await Page.evaluate(page, resize)
    let canvas = canvas(page)
    await canvas->Expect.target->Expect.attribute("width", "224")
    Expect.equal(await read(canvas, [pixel(156.0, 60.0)]), [safe])
  }),
)

verify(
  "renders a scene with mixed shapes and a local image",
  withPage(async page => {
    await Page.goto(page, arena ++ "?scene=1")
    let canvas = canvas(page)
    await Expect.poll(() => read(canvas, [pixel(56.0, 56.0)]))->Expect.pollEqual([safe])
    await Page.text(page, failedImage)->Expect.target->Expect.count(0)
    // The remaining samples are read after the image has decoded.
    let samples = await read(canvas, [pixel(56.0, 11.0), pixel(22.0, 84.0), pixel(90.0, 90.0)])
    Expect.equal(samples[0], Some([255, 221, 0, 255]))
    Expect.equal(samples[1], Some([255, 0, 0, 255]))
    samples[2]->Expect.value->Expect.valueNot->Expect.equalValue(Some(floor))
  }),
)

verify(
  "keeps the text equivalent when an image cannot be decoded",
  withPage(async page => {
    await Page.goto(page, arena ++ "?broken=1")
    await Page.text(page, "Center circle; triangle left, image right")
    ->Expect.target
    ->Expect.visible
    await Page.byRole(page, "status", {})->Expect.target->Expect.text(failedImage)
  }),
)

verify(
  "draws semantic safe and danger markers and a directional path",
  withPage(async page => {
    await Page.goto(page, arena ++ "?semantic=1")
    let canvas = canvas(page)
    await Expect.poll(() => read(canvas, [pixel(56.0, 56.0)]))->Expect.pollEqual([danger])
    await Page.text(page, "Move left; avoid the center")->Expect.target->Expect.visible
    Expect.equal(await read(canvas, [pixel(22.0, 33.0)]), [safe])
  }),
)

verify(
  "draws labeled markers with a text equivalent",
  withPage(async page => {
    await Page.init(page, CanvasObservations.install)
    await Page.goto(page, arena ++ "?labels=1")
    await Page.text(page, "Go to A; avoid 12")->Expect.target->Expect.visible
    await Expect.poll(async () => {
      let labels = await Page.evaluate(page, CanvasObservations.labels)
      labels->Array.map(((text, _, _)) => text)
    })->Expect.pollEqual(["A", "12"])
  }),
)
