open BrowserTest
module Host = SurfaceHostFixture
let fixture = BrowserServers.sourceUrl ++ "/tests/browser/content-options.html"
type storage
type exceptionPrototype
@val external storage: storage = "localStorage"
@send external read: (storage, string) => Null.t<string> = "getItem"
@send external store: (storage, string, string) => unit = "setItem"
@val external storageClass: exceptionPrototype = "Storage"
@get external prototype: exceptionPrototype => storage = "prototype"
@set external overrideWrite: (storage, (string, string) => unit) => unit = "setItem"
@new external jsError: string => exn = "Error"
@val @scope("document") external documentElement: node = "documentElement"
@get external scrollWidth: node => int = "scrollWidth"
@send external press: (keyboard, string) => promise<unit> = "press"

let appWidth = () => scrollWidth(documentElement)
let stored = () => read(storage, "rangbot.settings")
let unavailableStorage = () =>
  overrideWrite(prototype(storageClass), (_key, _value) => throw(jsError("Storage unavailable")))
let save = text => store(storage, "rangbot.settings", text)
let selectR12s = async (page, width) => {
  if width == 320 {
    await Page.exactRole(page, "button", "Choose encounter")->Locator.click
  }
  let search = Page.role(page, "textbox", "Find an encounter")
  let navigation = Page.role(page, "navigation", "Choose encounter")
  let result = navigation->Locator.byRole("button", {name: Pattern(/Lindwurm/)})
  if width == 1024 {
    await Locator.fill(search, "R 12 S")
    await result->Expect.target->Expect.visible
    await Locator.fill(search, "R12SS")
    await result->Expect.target->Expect.hidden
  }
  await Locator.fill(search, width == 320 ? "린드블룸" : "R12S")
  await result
  ->Locator.byText(Label("Dawntrail / Raids"), {exact: true})
  ->Expect.target
  ->Expect.visible
  if width == 320 {
    await Locator.fill(search, "헤비급 4층")
    await result->Expect.target->Expect.visible
  }
  await result->Locator.press("Enter")
  await Page.byRole(page, "heading", {name: Pattern(/Lindwurm/)})->Expect.target->Expect.focused
}
let strategies = page => Page.exactRole(page, "tab", "Combat strategies")->Locator.click
let region = (page, id) => Page.exactRole(page, "region", id)
let strategy = locator => Locator.exactRole(locator, "combobox", "Strategy")
let reminder = locator => Locator.exactRole(locator, "switch", "Enable reminder")
let option = (page, text) => Page.exactRole(page, "option", text)

[320, 1024]->Array.forEach(width => {
  verify(
    "persists content strategies offline without overflow at " ++ Int.toString(width) ++ "px",
    withPage(async page => {
      await Page.resize(page, {width, height: 720})
      await Page.goto(page, "/")
      await strategies(page)
      await selectR12s(page, width)
      let strategy = Page.exactRole(page, "combobox", "Replication 2")
      await strategy->Expect.target->Expect.text("Basic guidance")
      await Locator.click(strategy)
      await option(page, "Banana Codex")->Expect.target->Expect.enabled
      await option(page, "DN")->Locator.click
      await strategy->Expect.target->Expect.text("DN")
      await Expect.poll(() => Page.evaluate(page, stored))->Expect.pollContains(
        "\"dt-raid-r12s.replication2Strategy\" = \"dn\"",
      )
      Expect.equal(await Page.evaluate(page, appWidth), width)
      let _ = await Page.reload(page)
      await strategies(page)
      await selectR12s(page, width)
      await strategy->Expect.target->Expect.text("DN")
    }),
  )
})

verify(
  "renders unrelated options with distinct namespaces and non-none defaults",
  withPage(async page => {
    await Page.resize(page, {width: 320, height: 720})
    await Page.goto(page, fixture)
    let first = region(page, "first")
    let second = region(page, "second")
    await strategy(first)->Expect.target->Expect.text("South")
    await strategy(first)->Locator.click
    await option(page, "West")->Expect.target->Expect.disabled
    await option(page, "North")->Locator.click
    await Page.exactRole(page, "button", "Choose encounter")->Locator.click
    await Page.role(page, "textbox", "Find an encounter")->Locator.fill("second")
    await Page.role(page, "navigation", "Choose encounter")
    ->Locator.byRole("button", {name: Pattern(/^second/)})
    ->Locator.click
    await reminder(second)->Expect.target->Expect.checked
    await strategy(second)->Expect.target->Expect.text("South")
    await Expect.poll(() => Page.evaluate(page, stored))->Expect.pollContains(
      "\"first.strategy\" = \"north\"",
    )
    Expect.equal(await Page.evaluate(page, appWidth), 320)
  }),
)

verify(
  "keeps a declared ungrouped group distinct from options with no group",
  withPage(async page => {
    let errors = Page.errorLog(page)
    await Page.goto(page, fixture)
    let first = region(page, "first")
    await first->Locator.exactRole("group", "first")->strategy->Expect.target->Expect.text("South")
    await reminder(first)->Expect.target->Expect.checked
    Expect.equal(errors, [])
  }),
)

verify(
  "retains the stored selection and reports a write failure",
  withPage(async page => {
    await Page.goto(page, fixture)
    let first = region(page, "first")
    let strategy = strategy(first)
    await Page.evaluate(page, unavailableStorage)
    await Locator.click(strategy)
    await option(page, "North")->Locator.click
    await strategy->Expect.target->Expect.text("South")
    await Page.byRole(page, "alert", {})
    ->Expect.target
    ->Expect.containsText("Settings could not be loaded or saved")
    await Locator.click(strategy)
    await option(page, "South")->Expect.target->Expect.attribute("aria-selected", "true")
    await press(Page.keyboard(page), "Escape")
    let reminder = reminder(first)
    await Locator.click(reminder)
    await reminder->Expect.target->Expect.checked
  }),
)

verify(
  "repairs an invalid saved choice without deleting unrelated data",
  withPage(async page => {
    let preferences = `version = 12
overlayScale = 100
overlayStyle = "light"
timelineDensity = "comfortable"
uiLanguage = "en"
contentLanguage = "ko"
logLanguage = "followPlugin"
speechEnabled = true
soundEnabled = true
overlayAlerts = true
overlayTimeline = true
[triggerOptions]
"first.strategy" = "invalid"
"other.keep" = "preserved"`
    await Page.initWith(page, save, preferences)
    await Page.goto(page, fixture)
    let strategy = strategy(region(page, "first"))
    await strategy->Expect.target->Expect.attribute("aria-invalid", "true")
    await Locator.focus(strategy)
    await press(Page.keyboard(page), "Space")
    await option(page, "North")->Locator.press("Enter")
    await strategy->Expect.target->Expect.text("North")
    await strategy->Expect.target->Expect.attribute("aria-invalid", "false")
    (await Page.evaluate(page, stored))
    ->Expect.value
    ->Expect.contains("\"other.keep\" = \"preserved\"")
  }),
)

verify(
  "opens the current fight only when requested",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    await Page.resize(page, {width: 1024, height: 720})
    await Page.goto(page, "/")
    await strategies(page)
    await Page.role(page, "textbox", "Find an encounter")->Locator.fill("South Horn")
    await Page.role(page, "navigation", "Choose encounter")
    ->Locator.byRole("button", {name: Pattern(/South Horn/)})
    ->Locator.click
    let heading = Page.byRole(page, "heading", {name: Pattern(/South Horn/)})
    await heading->Expect.target->Expect.visible
    let sourceId = "current-fight"
    await Host.sendInput(page, Host.raw({"kind": "inputStarted", "sourceId": sourceId}))
    await Host.sendInput(
      page,
      Host.raw({
        "kind": "zoneSnapshot",
        "sourceId": sourceId,
        "sequence": 1,
        "elapsedMs": 0,
        "zoneId": "52F",
      }),
    )
    let current = Page.role(page, "button", "Open current encounter")
    await current->Expect.target->Expect.visible
    await heading->Expect.target->Expect.visible
    await Locator.click(current)
    await Page.byRole(page, "heading", {name: Pattern(/Lindwurm/)})->Expect.target->Expect.focused
  }),
)
