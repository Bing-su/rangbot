open BrowserTest
module Host = SurfaceHostFixture

type context
type imageData
type pixels
type alpha = {corner: int, maximum: int}
@send external context: (node, @as("2d") _) => context = "getContext"
@get external width: node => int = "width"
@get external height: node => int = "height"
@send external image: (context, int, int, int, int) => imageData = "getImageData"
@get external pixels: imageData => pixels = "data"
@get external length: pixels => int = "length"
@get_index external channel: (pixels, int) => int = ""
@val @scope("Math") external largest: (int, int) => int = "max"
@send external keyboardPress: (keyboard, string) => promise<unit> = "press"
@send external mouseClick: (mouse, float, float) => promise<unit> = "click"

let readAlpha = element => {
  let pixels = pixels(image(context(element), 0, 0, width(element), height(element)))
  let maximum = ref(0)
  for pixel in 0 to length(pixels) / 4 - 1 {
    maximum := largest(maximum.contents, channel(pixels, pixel * 4 + 3))
  }
  ({corner: channel(pixels, 3), maximum: maximum.contents}: alpha)
}
let alpha = canvas => Locator.evaluate(canvas, readAlpha)
let background = page => Page.role(page, "spinbutton", "Background opacity")
let content = page => Page.role(page, "spinbutton", "Content opacity")
let select = page => Page.role(page, "group", "Overlay to position")
let selectAlerts = page => Locator.exactRole(select(page), "button", "Alerts")->Locator.click
let example = page => Page.role(page, "img", "Example timeline and alert")->Locator.locate("canvas")
let setOpacity = async (control, value) => {
  await Locator.fill(control, value)
  await Locator.press(control, "Tab")
}
let layers = (canvas, corner, maximum) =>
  Expect.poll(() => alpha(canvas))->Expect.pollEqual({corner, maximum})

verify(
  "saves independent background/content opacity and supports keyboard sliders",
  withPage(async page => {
    await Page.goto(page, "/")
    let bg = background(page)
    let fg = content(page)
    await bg->Expect.target->Expect.hasValue("80")
    await fg->Expect.target->Expect.hasValue("100")
    await Page.role(page, "slider", "Background opacity")->Locator.focus
    await keyboardPress(Page.keyboard(page), "ArrowLeft")
    await bg->Expect.target->Expect.hasValue("79")
    await setOpacity(fg, "45")
    await selectAlerts(page)
    await bg->Expect.target->Expect.hasValue("80")
    await fg->Expect.target->Expect.hasValue("100")
    let _ = await Page.reload(page)
    await bg->Expect.target->Expect.hasValue("79")
    await fg->Expect.target->Expect.hasValue("45")
  }),
)

verify(
  "keeps opacity thumbs contained at both pointer endpoints",
  withPage(async page => {
    await Page.resize(page, {width: 320, height: 720})
    await Page.goto(page, "/")
    let track = Page.locate(page, "[data-slot=\"slider\"]")->Locator.first
    let value = background(page)
    let thumb = Page.role(page, "slider", "Background opacity")
    await thumb->Expect.target->Expect.visible
    await Locator.scroll(track)
    let bounds = (await Locator.box(track))->Null.toOption->Option.getOrThrow
    let y = bounds.y +. bounds.height /. 2.0
    await mouseClick(Page.mouse(page), bounds.x +. bounds.width -. 0.1, y)
    await value->Expect.target->Expect.hasValue("100")
    await mouseClick(Page.mouse(page), bounds.x +. 0.1, y)
    await value->Expect.target->Expect.hasValue("0")
    let thumbBounds = (await Locator.box(thumb))->Null.toOption->Option.getOrThrow
    thumbBounds.x->Expect.value->Expect.atLeast(0.0)
    (thumbBounds.x +. thumbBounds.width)->Expect.value->Expect.atMost(320.0)
  }),
)

verify(
  "fades the timeline's completed content layer independently of its background",
  withPage(async page => {
    await Page.goto(page, "/")
    let canvas = example(page)
    await layers(canvas, 204, 255)
    await setOpacity(background(page), "0")
    await layers(canvas, 0, 255)
    await setOpacity(content(page), "50")
    await layers(canvas, 0, 128)
    await setOpacity(content(page), "0")
    await layers(canvas, 0, 0)
    await setOpacity(background(page), "100")
    await layers(canvas, 255, 255)
  }),
)

verify(
  "applies alert opacity without inheriting timeline values",
  withPage(async page => {
    await Page.goto(page, "/")
    await selectAlerts(page)
    let canvas = example(page)
    await setOpacity(background(page), "0")
    await setOpacity(content(page), "50")
    await layers(canvas, 0, 128)
    await setOpacity(content(page), "0")
    await layers(canvas, 0, 0)
  }),
)

verify(
  "keeps positioning borders visible when both layers are hidden",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    await Page.goto(page, "/")
    await setOpacity(background(page), "0")
    await setOpacity(content(page), "0")
    await Host.sendInput(
      page,
      Host.raw({"kind": "positionStatus", "surface": "timeline", "enabled": true}),
    )
    await Expect.poll(async () =>
      (await alpha(Page.locate(page, "#native-timeline"))).maximum
    )->Expect.pollSame(255)
  }),
)
