open BrowserTest
base(BrowserServers.sourceUrl)

let textSchema = ZodSchema.array(ZodSchema.text())
let labels = async page => {
  let entries = await Page.evaluate(page, CanvasObservations.labels)
  entries->Array.map(((text, _, _)) => text)->ZodSchema.parse(textSchema, _)
}
[320, 640, 1100]->Array.forEach(width => {
  verify(
    "renders actual R12S choice paths at " ++ Int.toString(width) ++ "px",
    withPage(async page => {
      let errors = Page.errorLog(page)
      await Page.init(page, CanvasObservations.install)
      await Page.resize(page, {width: width + 16, height: 480})
      let url = "/tests/browser/choice-canvas.html?width=" ++ Int.toString(width)
      let canvas = Page.locate(page, "canvas")
      await Page.goto(page, url)
      await canvas->Expect.target->Expect.attribute("data-ready", "true")
      let names = await labels(page)
      Expect.equal(
        names,
        Expect.containing([
          "Serpentine Scourge Left",
          "Serpentine Scourge Right",
          "Raptor Knuckles Northeast",
          "Raptor Knuckles Northwest",
          "~16",
        ]),
      )
      await Page.goto(page, url ++ "&selected")
      await canvas->Expect.target->Expect.attribute("data-ready", "true")
      let selected = await labels(page)
      selected->Expect.value->Expect.contains("Path 1 confirmed")
      let first = selected->Array.indexOf("Serpentine Scourge Left")
      first->Expect.value->Expect.atLeast(0)
      Expect.equal(selected[first + 1], Some("13"))
      // Names can recur in later choices. The completed choice loses its estimate marker.
      selected->Expect.value->Expect.valueNot->Expect.contains("~13")
      Expect.equal(errors, [])
    }),
  )
})
