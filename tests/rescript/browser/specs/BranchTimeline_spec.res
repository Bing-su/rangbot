open BrowserTest

base(BrowserServers.sourceUrl)

// Check the compact preview without inventing a progress fill for future alternatives.
verify(
  "stacks three equivalent choices without inventing countdown fills",
  withPage(async page => {
    await Page.goto(page, "/tests/browser/timeline.html?branches=three")
    let ice = Page.exactRole(page, "list", "Ice")
    let fire = Page.exactRole(page, "list", "Fire")
    await Page.exactRole(page, "list", "Thunder")->Expect.target->Expect.visible
    let (iceBox, fireBox) = await Promise.all2((Locator.box(ice), Locator.box(fire)))
    let ice = iceBox->Null.toOption
    let fire = fireBox->Null.toOption
    Expect.equal(ice->Option.map(box => box.x), fire->Option.map(box => box.x))
    ice->Option.map(box => box.y)->Expect.value->Expect.less(fire->Option.mapOr(0.0, box => box.y))
    await Locator.locate(Page.exactRole(page, "list", "Ice"), "[aria-hidden=\"true\"]")
    ->Expect.target
    ->Expect.count(0)
  }),
)
