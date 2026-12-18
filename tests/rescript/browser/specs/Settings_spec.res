open BrowserTest
module Host = SurfaceHostFixture
module Settings = BrowserSettingsFixture
module Bridge = BridgeHostFixture

type canvasContext
type image
type pixels
type storage
type storageClass
type css
type range
type rightEdge = {right: float}
type fonts
@send external hover: locator => promise<unit> = "hover"
type visibilityOptions = {ratio?: float}
@send external viewport: (matcher, visibilityOptions) => promise<unit> = "toBeInViewport"
@send external runFor: (Clock.clock, int) => promise<unit> = "runFor"
@send external attributeMatches: (matcher, string, RegExp.t) => promise<unit> = "toHaveAttribute"
@send external pollGreater: (pollMatcher, 'number) => promise<unit> = "toBeGreaterThan"
@send external press: (keyboard, string) => promise<unit> = "press"
@send external filter: (locator, {"hasText": string}) => locator = "filter"
@send external media: (page, {"colorScheme": string}) => promise<unit> = "emulateMedia"
@module("@playwright/test") @scope("test")
external describe: (string, unit => unit) => unit = "describe"
@module("@playwright/test") @scope("test")
external locale: {"locale": string} => unit = "use"
@val @scope("document") external root: node = "documentElement"
@val @scope("document") external fonts: fonts = "fonts"
@get external ready: fonts => promise<fonts> = "ready"
@val @scope("document") external range: unit => range = "createRange"
@send external select: (range, node) => unit = "selectNodeContents"
@send external rootBounds: node => rightEdge = "getBoundingClientRect"
@send external rangeBounds: range => rightEdge = "getBoundingClientRect"
@get external scrollHeight: node => int = "scrollHeight"
@get external scrollWidth: node => int = "scrollWidth"
@get external clientWidth: node => int = "clientWidth"
@get external scrollTop: node => int = "scrollTop"
@set external scrollTo: (node, int) => unit = "scrollTop"
@val external computed: node => css = "getComputedStyle"
@get external backgroundColor: css => string = "backgroundColor"
@send external context: (node, @as("2d") _) => canvasContext = "getContext"
@send external image: (canvasContext, int, int, int, int) => image = "getImageData"
@get external data: image => pixels = "data"
@get_index external byte: (pixels, int) => int = ""
@send external some: (pixels, (int, int) => bool) => bool = "some"
@val external storage: storage = "localStorage"
@val external storageClass: storageClass = "Storage"
@get external storagePrototype: storageClass => storage = "prototype"
@send external store: (storage, string, string) => unit = "setItem"
@set external setStore: (storage, (string, string) => unit) => unit = "setItem"
@send external read: (storage, string) => Null.t<string> = "getItem"
@val external global: 'global = "globalThis"
@val @scope("Object") external define: ('global, string, 'property) => unit = "defineProperty"
@new external jsError: string => exn = "Error"
@send
external selectedRole: (page, string, {"name": string, "selected": bool}) => locator = "getByRole"

let tab = (page, name) => Page.exactRole(page, "tab", name)
let openTab = (page, name) => tab(page, name)->Locator.click
let panel = (page, name) => Page.exactRole(page, "tabpanel", name)
let text = (page, label) => Page.text(page, label)->Expect.target->Expect.visible
let exact = (page, label) => Page.byText(page, Label(label), {exact: true})
let button = (page, name) => Page.role(page, "button", name)
let toggle = (page, name) => Page.role(page, "switch", name)
let combo = (page, name) => Page.role(page, "combobox", name)
let choose = Settings.chooseSetting
let send = (page, data) => Host.sendInput(page, Host.raw(data))
let install = page => Host.installSurfaceHost(page, None)
let canvas = page => Page.role(page, "img", "Example timeline and alert")->Locator.locate("canvas")
let surface = (page, name) =>
  Page.role(page, "group", "Overlay to position")->Locator.exactRole("button", name)->Locator.click
let inView = (locator, options) => locator->Expect.target->viewport(options)
let scroll = element => scrollTo(element, scrollHeight(element))
let top = element => scrollTop(element)
let appWidth = () => scrollWidth(root)
let appHeight = () => scrollHeight(root)
let key = (page, key) => press(Page.keyboard(page), key)
let rerender = async page => {
  let _ = await Page.reload(page)
}
let stored = () => read(storage, "rangbot.settings")
let save = value => store(storage, "rangbot.settings", value)
let storageWarning = "Settings could not be loaded or saved. Changes may not persist."
let placementWarning = "The saved overlay position is unavailable. Move the overlay to a visible monitor."

[1257, 320]->Array.forEach(width => {
  verify(
    `keeps navigation fixed while diagnostics scrolls at ${Int.toString(width)}px`,
    withPage(async page => {
      await Page.resize(page, {width, height: 480})
      await Page.goto(page, "/")
      let navigation = Page.exactRole(page, "tablist", "Plugin sections")
      let diagnostics = Locator.exactRole(navigation, "tab", "Diagnostics")
      let encounter = Locator.exactRole(navigation, "tab", "Encounter")
      await navigation->Expect.target->Expect.visible
      let _ = await Page.evaluateAsync(page, () => ready(fonts))
      let original = await Locator.box(navigation)
      let diagnosticsOriginal = await Locator.box(diagnostics)
      await Locator.click(diagnostics)
      await tab(page, "Full Test")->Expect.target->Expect.visible
      Expect.equal(await Locator.box(navigation), original)
      Expect.equal(await Locator.box(diagnostics), diagnosticsOriginal)
      await inView(encounter, {})
      let panel = panel(page, "Diagnostics")
      await Locator.evaluate(panel, scroll)
      (await Locator.evaluate(panel, top))->Int.toFloat->Expect.value->Expect.greater(0.0)
      Expect.equal(await Locator.box(navigation), original)
      await inView(encounter, {})
      Expect.equal(await Page.evaluate(page, appHeight), 480)
      await step(
        "open the connection check from a scrolled page",
        async () => {
          await Page.byRole(
            page,
            "button",
            {name: Pattern(/Diagnostics · Waiting for ACT/)},
          )->Locator.click
          await Expect.poll(() => Locator.evaluate(panel, top))->Expect.pollSame(0)
          await inView(tab(page, "Full Test"), {})
        },
      )
      await Locator.click(encounter)
      Expect.equal(await Locator.box(navigation), original)
    }),
  )
})

let background = element => backgroundColor(computed(element))
verify(
  "gives navigation hover feedback and preserves keyboard focus",
  withPage(async page => {
    await Page.goto(page, "/")
    let navigation = Page.exactRole(page, "tablist", "Plugin sections")
    let encounter = Locator.exactRole(navigation, "tab", "Encounter")
    let settings = Locator.exactRole(navigation, "tab", "App settings")
    let initial = await Locator.evaluate(encounter, background)
    await hover(encounter)
    await encounter->Expect.target->Expect.not->Expect.css("background-color", Label(initial))
    await encounter->Expect.target->Expect.css("cursor", Label("pointer"))
    let initialSettings = await Locator.evaluate(settings, background)
    await hover(settings)
    await settings
    ->Expect.target
    ->Expect.not
    ->Expect.css("background-color", Label(initialSettings))
    await Locator.focus(settings)
    await key(page, "ArrowUp")
    await encounter->Expect.target->Expect.focused
    await encounter->Expect.target->Expect.css("outline-style", Label("solid"))
  }),
)

let margins = element => {
  let canvas = context(element)
  [byte(data(image(canvas, 1, 2, 1, 1)), 3), byte(data(image(canvas, 1, 60, 1, 1)), 3)]
}
verify(
  "keeps saved preview bounds and leaves alert margins transparent",
  withPage(async page => {
    await Page.goto(page, "/")
    let canvas = canvas(page)
    await canvas->Expect.target->Expect.attribute("width", "380")
    await canvas->Expect.target->Expect.attribute("height", "440")
    await surface(page, "Alerts")
    await canvas->Expect.target->Expect.attribute("width", "560")
    await Expect.poll(() => Locator.evaluate(canvas, margins))->Expect.pollEqual([0, 0])
  }),
)

[("timeline", "Timeline", Host.Timeline), ("alerts", "Alerts", Host.Alerts)]->Array.forEach(((
  label,
  name,
  target,
)) => {
  verify(
    `previews the hidden ${label} surface without enabling live output`,
    withPage(async page => {
      await install(page)
      await Page.goto(page, "/")
      await toggle(page, "Timeline")->Locator.click
      await toggle(page, "Alerts")->Locator.click
      await send(page, {"kind": "spikeCounts", "live": 5, "imported": 0})
      await surface(page, name)
      await Page.exactRole(page, "button", "Show in game")->Locator.click
      await Expect.poll(async () => (await Host.surfaceFrame(page, target)).height)->pollGreater(
        2.0,
      )
      Expect.equal((await Host.surfaceFrame(page, target)).preview, true)
      await toggle(page, "Timeline")->Expect.target->Expect.attribute("aria-checked", "false")
      await toggle(page, "Alerts")->Expect.target->Expect.attribute("aria-checked", "false")
    }),
  )
})

verify(
  "persists overlay section visibility independently",
  withPage(async page => {
    await Page.goto(page, "/")
    await toggle(page, "Timeline")->Locator.click
    await choose(page, "Overlay timeline density", "Compact")
    await rerender(page)
    await toggle(page, "Timeline")->Expect.target->Expect.attribute("aria-checked", "false")
    await toggle(page, "Alerts")->Expect.target->Expect.attribute("aria-checked", "true")
    await combo(page, "Overlay timeline density")->Expect.target->Expect.text("Compact")
  }),
)

verify(
  "saves text scale independently of window width and reports rejection",
  withPage(async page => {
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    let preview = canvas(page)
    let posted = () =>
      Expect.poll(() => Page.evaluate(page, Bridge.posted))->Expect.pollContains(
        "rangbot:scale:125",
      )
    await preview->Expect.target->Expect.css("width", Label("380px"))
    await send(page, {"kind": "inputStarted", "sourceId": "scale-fixture"})
    await choose(page, "Text and icon scale", "125%")
    await preview->Expect.target->Expect.css("width", Label("380px"))
    await posted()
    await send(page, {"kind": "scaleStatus", "ok": false})
    await text(page, "Could not resize the overlay. Check its position and displays.")
    await rerender(page)
    await combo(page, "Text and icon scale")->Expect.target->Expect.text("125%")
    await send(page, {"kind": "inputStarted", "sourceId": "scale-fixture-2"})
    await posted()
  }),
)

verify(
  "persists independent language and speech preferences across reloads",
  withPage(async page => {
    await Page.goto(page, "/")
    await Page.role(page, "tab", "Content language")->Locator.click
    await choose(page, "Encounter language", "한국어")
    await Page.role(page, "tab", "Audio")->Locator.click
    await toggle(page, "Speech")->Locator.click
    await openTab(page, "App settings")
    await choose(page, "Interface language", "한국어")
    await rerender(page)
    await Page.role(page, "tab", "오디오")->Locator.click
    await toggle(page, "음성")->Expect.target->Expect.not->Expect.checked
    await Page.role(page, "tab", "콘텐츠 언어")->Locator.click
    await combo(page, "전투 콘텐츠 언어")->Expect.target->Expect.text("한국어")
    await openTab(page, "앱 설정")
    await combo(page, "화면 언어")->Expect.target->Expect.text("한국어")
  }),
)

let recordAudio: unit => unit = %raw(`() => {
  HTMLMediaElement.prototype.play = async function () { document.body.dataset.playedCue = this.src; };
}`)
[
  ("Sound + text", true, true),
  ("Sound only", false, true),
  ("Text only", true, false),
  ("None", false, false),
]->Array.forEach(((mode, showText, sound)) => {
  verify(
    `applies ${mode} to live alerts after reloading`,
    withPage(async page => {
      await install(page)
      await Page.init(page, recordAudio)
      await Page.goto(page, "/")
      await Page.role(page, "tab", "Audio")->Locator.click
      await choose(page, "Alert output", mode)
      await rerender(page)
      await Page.role(page, "tab", "Audio")->Locator.click
      await combo(page, "Alert output")->Expect.target->Expect.text(mode)
      let sourceId = "alert-output"
      await send(page, {"kind": "inputStarted", "sourceId": sourceId})
      await send(
        page,
        {
          "kind": "zoneSnapshot",
          "sourceId": sourceId,
          "sequence": 1,
          "elapsedMs": 0,
          "zoneId": "86",
        },
      )
      await send(
        page,
        {
          "kind": "log",
          "sourceId": sourceId,
          "sequence": 2,
          "elapsedMs": 10,
          "imported": false,
          "line": "[12:00:00.010] ChatLog 00:0038::rangbot grid",
        },
      )
      await openTab(page, "Diagnostics")
      await openTab(page, "Plugin Log")
      await Page.role(page, "list", "Recent alerts")
      ->Locator.byRole("listitem", {})
      ->filter({"hasText": "gridDiagram"})
      ->Expect.target
      ->Expect.visible
      await Expect.poll(
        async () => (await Host.surfaceFrame(page, Alerts)).height > 2.0,
      )->Expect.pollSame(showText)
      let body = Page.locate(page, "body")->Expect.target
      if sound {
        await body->attributeMatches("data-played-cue", /alert.*\.webm$/)
      } else {
        await body->Expect.not->attributeMatches("data-played-cue", /.+/)
      }
    }),
  )
})

[1, 99]->Array.forEach(version => {
  verify(
    `preserves unsupported settings version ${Int.toString(version)} when a preference changes`,
    withPage(async page => {
      let raw = `version = ${Int.toString(version)}
uiLanguage = "future"`
      await Page.initWith(page, save, raw)
      await Page.goto(page, "/")
      await Page.role(page, "tab", "Content language")->Locator.click
      await text(page, storageWarning)
      await openTab(page, "App settings")
      await choose(page, "Interface language", "한국어")
      await Expect.poll(() => Page.evaluate(page, stored))->Expect.pollSame(raw)
    }),
  )
})

verify(
  "preserves corrupt settings while keyboard choices remain usable",
  withPage(async page => {
    let raw = "[broken"
    await Page.initWith(page, save, raw)
    await Page.goto(page, "/")
    await openTab(page, "App settings")
    await combo(page, "Interface language")->Locator.press("Enter")
    await key(page, "ArrowDown")
    await key(page, "Enter")
    await Page.locate(page, "html")->Expect.target->Expect.attribute("lang", "ko")
    await Expect.poll(() => Page.evaluate(page, stored))->Expect.pollSame(raw)
  }),
)

let rejectWrite = text =>
  setStore(storagePrototype(storageClass), (_key, _value) => throw(jsError(text)))
verify(
  "keeps previously saved settings when a later write fails",
  withPage(async page => {
    await Page.goto(page, "/")
    await Page.role(page, "tab", "Audio")->Locator.click
    let speech = toggle(page, "Speech")
    await Locator.click(speech)
    let saved = await Page.evaluate(page, stored)
    await Page.evaluateWith(page, rejectWrite, "Quota exceeded")
    await Locator.click(speech)
    await speech->Expect.target->Expect.checked
    await Expect.poll(() => Page.evaluate(page, stored))->Expect.pollSame(saved)
    await text(page, storageWarning)
  }),
)

verify(
  "reports storage write failures while retaining the active choice",
  withPage(async page => {
    await Page.initWith(page, rejectWrite, "Storage unavailable")
    await Page.goto(page, "/")
    await Page.role(page, "tab", "Audio")->Locator.click
    let speech = toggle(page, "Speech")
    await Locator.click(speech)
    await speech->Expect.target->Expect.not->Expect.checked
    await text(page, storageWarning)
    await openTab(page, "Diagnostics")
    await Page.role(page, "tab", "Plugin Log")->Locator.click
    await Page.byRole(page, "listitem", {})
    ->filter({"hasText": "Settings could not be loaded or saved."})
    ->Expect.target
    ->Expect.visible
  }),
)

let unavailable = () =>
  define(
    global,
    "localStorage",
    {
      "configurable": true,
      "get": () => throw(jsError("Storage unavailable")),
    },
  )
verify(
  "reports an unavailable storage service without stopping the app",
  withPage(async page => {
    await Page.init(page, unavailable)
    await Page.goto(page, "/")
    await text(page, storageWarning)
    await openTab(page, "Diagnostics")
    await text(page, "Encounter data loaded.")
  }),
)

verify(
  "saves a positioned overlay and requests restoration on the next connection",
  withPage(async page => {
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    await send(
      page,
      {
        "enabled": false,
        "kind": "positionStatus",
        "surface": "timeline",
        "position": {"left": -1200, "top": 45},
      },
    )
    let saved = () =>
      Expect.poll(() => Page.evaluate(page, stored))->Expect.pollContains("left = -1200")
    await saved()
    await rerender(page)
    await send(page, {"kind": "inputStarted", "sourceId": "position-fixture"})
    await Expect.poll(async () => {
      let messages = await Page.evaluate(page, Bridge.posted)
      messages->Array.join(",")
    })->Expect.pollContains("rangbot:position:set:-1200,45")
    await send(page, {"kind": "positionRestore", "surface": "timeline", "ok": false})
    await text(page, placementWarning)
    await saved()
  }),
)

[("timeline", "Timeline", "alerts"), ("alerts", "Alerts", "timeline")]->Array.forEach(((
  failed,
  name,
  other,
)) => {
  verify(
    `keeps ${failed} errors until that surface recovers`,
    withPage(async page => {
      await install(page)
      await Page.goto(page, "/")
      let warning = Page.text(page, placementWarning)
      await Host.sendInputs(
        page,
        [
          Host.raw({"kind": "positionRestore", "surface": failed, "ok": false}),
          Host.raw({"kind": "positionRestore", "surface": other, "ok": true}),
        ],
      )
      await warning->Expect.target->Expect.containsText(name)
      await send(page, {"kind": "positionRestore", "surface": failed, "ok": true})
      await warning->Expect.target->Expect.count(0)
    }),
  )
})

let darkPreference = () => store(storage, "rangbot.act.theme", "dark")
verify(
  "keeps ACT light even with a dark system and a saved dark preference",
  withPage(async page => {
    await media(page, {"colorScheme": "dark"})
    await Page.init(page, darkPreference)
    await Page.goto(page, "/")
    await toggle(page, "Dark mode")->Expect.target->Expect.count(0)
    let root = Page.locate(page, "html")
    await root->Expect.target->Expect.css("color-scheme", Label("light"))
    await rerender(page)
    await root->Expect.target->Expect.css("color-scheme", Label("light"))
  }),
)

let containsText = element => {
  let range = range()
  select(range, element)
  rangeBounds(range).right <= rootBounds(element).right
}
verify(
  "fits narrow navigation and keeps language names pronounceable in both languages",
  withPage(async page => {
    await Page.resize(page, {width: 320, height: 740})
    await Page.goto(page, "/")
    let check = async (navigation, diagnostics, settings, label) => {
      let sidebar = Page.exactRole(page, "tablist", navigation)
      let tab = Locator.exactRole(sidebar, "tab", diagnostics)
      Expect.equal(await Locator.evaluate(tab, containsText), true)
      await openTab(page, settings)
      let selector = Page.exactRole(page, "combobox", label)
      await selector->Locator.press("Enter")
      let korean =
        Page.role(page, "option", "한국어")->Locator.byText(Label("한국어"), {exact: true})
      await korean->Expect.target->Expect.attribute("lang", "ko")
      await key(page, "Escape")
      await selector->Expect.target->Expect.focused
    }
    await check("Plugin sections", "Diagnostics", "App settings", "Interface language")
    await choose(page, "Interface language", "한국어")
    await check("플러그인 화면", "진단", "앱 설정", "화면 언어")
    await combo(page, "화면 언어")
    ->Locator.text("한국어")
    ->Expect.target
    ->Expect.attribute("lang", "ko")
    await Page.locate(page, "html")->Expect.target->Expect.css("color-scheme", Label("light"))
  }),
)

let contentFits = element => scrollWidth(element) <= clientWidth(element)
let hasLabelPixels = element => {
  let pixels = data(image(context(element), 34, 48, 150, 72))
  some(pixels, (red, index) => mod(index, 4) == 0 && red < 90 && byte(pixels, index + 3) > 160)
}
[(800, 500, false), (960, 600, true), (1200, 700, false)]->Array.forEach(((
  width,
  height,
  dark,
)) => {
  let name = `shows overlay actions and canvas in the initial ${Int.toString(
      width,
    )}×${Int.toString(height)} viewport`
  verify(
    name,
    withPage(async page => {
      await Page.resize(page, {width, height})
      await Page.goto(page, "/")
      let canvas = canvas(page)
      await inView(Page.role(page, "group", "Overlay to position"), {ratio: 1.0})
      await inView(button(page, "Show in game"), {ratio: 1.0})
      await inView(button(page, "Move / resize overlay"), {ratio: 1.0})
      await canvas->Expect.target->Expect.attribute("width", "380")
      await inView(canvas, {ratio: 0.12})
      Expect.equal(await Locator.evaluate(panel(page, "Encounter"), contentFits), true)
      if width >= 960 {
        // The canvas heading and a complete timeline row fit in the first 120 pixels.
        await inView(canvas, {ratio: 120.0 /. 440.0})
        await Expect.poll(() => Locator.evaluate(canvas, hasLabelPixels))->Expect.pollSame(true)
      }
      if width >= 1200 {
        await inView(combo(page, "Text and icon scale"), {ratio: 1.0})
      }
      Expect.equal(await Page.evaluate(page, appWidth), width)
      if dark {
        await choose(page, "Overlay style", "Dark")
        await inView(canvas, {ratio: 0.12})
      }
    }),
  )
})

verify(
  "keeps audio preferences when alert output temporarily excludes sound",
  withPage(async page => {
    await Page.goto(page, "/")
    await openTab(page, "Audio")
    let voice = Page.exactRole(page, "switch", "Speech")
    let effects = Page.exactRole(page, "switch", "Sound effects")
    await Locator.click(voice)
    await choose(page, "Alert output", "Text only")
    await voice->Expect.target->Expect.disabled
    await effects->Expect.target->Expect.disabled
    await choose(page, "Alert output", "Sound + text")
    await voice->Expect.target->Expect.enabled
    await voice->Expect.target->Expect.not->Expect.checked
    await effects->Expect.target->Expect.checked
  }),
)

verify(
  "shows shared encounter controls and app-wide language controls on their own pages",
  withPage(async page => {
    await Page.goto(page, "/")
    let encounter = panel(page, "Encounter")
    let settings = panel(page, "App settings")
    let shared = Locator.text(encounter, "Applies to all encounters.")
    await shared->Expect.target->Expect.visible
    await encounter->Locator.role("combobox", "Game log language")->Expect.target->Expect.count(0)
    await encounter->Locator.exactRole("tab", "Content language")->Locator.click
    await encounter->Locator.role("combobox", "Encounter language")->Expect.target->Expect.visible
    await encounter->Locator.exactRole("tab", "Combat strategies")->Locator.click
    await shared->Expect.target->Expect.count(0)
    await openTab(page, "App settings")
    await settings->Locator.byRole("combobox", {})->Expect.target->Expect.count(2)
    await settings->Locator.role("combobox", "Interface language")->Expect.target->Expect.visible
    await choose(page, "Game log language", "English")
    await settings
    ->Locator.role("combobox", "Game log language")
    ->Expect.target
    ->Expect.text("English")
    await Expect.poll(() => Page.evaluate(page, stored))->Expect.pollContains(
      "logLanguage = \"en\"",
    )
  }),
)

describe("system language preferences", () => {
  locale({"locale": "ko-KR"})
  verify(
    "defaults to Korean and keeps the automatic choices selectable after reload",
    withPage(async page => {
      await Page.goto(page, "/")
      let root = Page.locate(page, "html")
      await root->Expect.target->Expect.attribute("lang", "ko")
      await openTab(page, "콘텐츠 언어")
      await combo(page, "전투 콘텐츠 언어")
      ->Expect.target
      ->Expect.text("화면 언어 따르기")
      await openTab(page, "앱 설정")
      await combo(page, "화면 언어")->Expect.target->Expect.text("시스템 언어")
      await choose(page, "화면 언어", "English")
      await root->Expect.target->Expect.attribute("lang", "en")
      await rerender(page)
      await root->Expect.target->Expect.attribute("lang", "en")
      await openTab(page, "App settings")
      await choose(page, "Interface language", "System language")
      await root->Expect.target->Expect.attribute("lang", "ko")
      await Expect.poll(() => Page.evaluate(page, stored))->Expect.pollContains(
        "uiLanguage = \"system\"",
      )
    }),
  )
})

verify(
  "uses the current FFXIV language and leaves a manual choice fixed",
  withPage(async page => {
    await install(page)
    await Page.goto(page, "/")
    await openTab(page, "App settings")
    let language = combo(page, "Game log language")
    let unspecified = exact(page, "Unspecified")
    let korean = exact(page, "Detected Korean")
    await language->Expect.target->Expect.text("Follow FFXIV plugin")
    await unspecified->Expect.target->Expect.visible
    await send(page, {"kind": "inputStarted", "sourceId": "language-first", "logLanguage": "ko"})
    await korean->Expect.target->Expect.visible
    await step("manual choice overrides the observed language", async () => {
      await choose(page, "Game log language", "English")
      await send(page, {"kind": "inputStarted", "sourceId": "language-second", "logLanguage": "ko"})
      await language->Expect.target->Expect.text("English")
      await korean->Expect.target->Expect.count(0)
      await choose(page, "Game log language", "Follow FFXIV plugin")
      await korean->Expect.target->Expect.visible
    })
    await send(
      page,
      {"kind": "inputStarted", "sourceId": "language-third", "logLanguage": Null.null},
    )
    await send(
      page,
      {
        "kind": "spikeCounts",
        "live": 0,
        "imported": 0,
        "gameLogLanguage": {"sourceId": "language-second", "locale": "fr"},
      },
    )
    await unspecified->Expect.target->Expect.visible
    await send(
      page,
      {
        "kind": "spikeCounts",
        "live": 0,
        "imported": 0,
        "gameLogLanguage": {"sourceId": "language-third", "locale": "ja"},
      },
    )
    await exact(page, "Detected Japanese")->Expect.target->Expect.visible
    await send(
      page,
      {"kind": "sourceLost", "sourceId": "language-third", "elapsedMs": 1, "sequence": 1},
    )
    await unspecified->Expect.target->Expect.visible
  }),
)

verify(
  "shows keyboard labels and opens the connection check from compact navigation",
  withPage(async page => {
    await Page.resize(page, {width: 320, height: 500})
    await Page.goto(page, "/")
    await key(page, "Tab")
    let encounter = tab(page, "Encounter")
    await encounter->Expect.target->Expect.focused
    await inView(Locator.text(encounter, "Encounter"), {ratio: 1.0})
    await key(page, "Tab")
    let status = Page.byRole(page, "button", {name: Pattern(/Diagnostics · Waiting for ACT/)})
    await status->Expect.target->Expect.focused
    await inView(Locator.byText(status, Pattern(/Waiting for ACT/), {}), {ratio: 1.0})
    await key(page, "Enter")
    await selectedRole(page, "tab", {"name": "Full Test", "selected": true})
    ->Expect.target
    ->Expect.visible
  }),
)

verify(
  "fits long translated values inside the trigger and its menu",
  withPage(async page => {
    await Page.resize(page, {width: 800, height: 500})
    await Page.goto(page, "/")
    let check = async (label, value) => {
      let trigger = Page.exactRole(page, "combobox", label)
      await trigger->Expect.target->Expect.text(value)
      Expect.equal(await Locator.evaluate(trigger, contentFits), true)
      await Locator.click(trigger)
      let option = Page.exactRole(page, "option", value)
      await option->Expect.target->Expect.visible
      Expect.equal(await Locator.evaluate(option, contentFits), true)
      await key(page, "Escape")
    }
    await button(page, "Advanced timeline settings")->Locator.click
    await check("Countdown decimals", "Under 10 seconds")
    await Page.role(page, "tab", "Content language")->Locator.click
    await check("Encounter language", "Follow interface language")
  }),
)

verify(
  "redraws identical game samples after leaving or expiry without live input",
  withPage(async page => {
    await install(page)
    await Clock.install(page)
    await Page.goto(page, "/")
    await send(page, {"kind": "spikeCounts", "live": 0, "imported": 0})
    let sample = button(page, "Show in game")
    let frame = async () => (await Host.surfaceFrame(page, Timeline)).frameId
    await Locator.click(sample)
    await Expect.poll(frame)->pollGreater(0.0)
    let first = await frame()
    await openTab(page, "App settings")
    await openTab(page, "Encounter")
    await Locator.click(sample)
    await Expect.poll(frame)->pollGreater(first)
    let second = await frame()
    await Clock.advance(page, 4500)
    await Locator.click(sample)
    await Expect.poll(frame)->pollGreater(second)
  }),
)

let changeBrowserLanguage: string => unit = %raw(`language => {
  Object.defineProperty(navigator, 'languages', { configurable: true, value: [language] });
  window.dispatchEvent(new Event('languagechange'));
}`)

verify(
  "follows system language changes without replacing manual preferences",
  withPage(async page => {
    await Page.goto(page, "/")
    let root = Page.locate(page, "html")
    await root->Expect.target->Expect.attribute("lang", "en")
    await Page.evaluateWith(page, changeBrowserLanguage, "ko-KR")
    await root->Expect.target->Expect.attribute("lang", "ko")
    await openTab(page, "앱 설정")
    await choose(page, "화면 언어", "한국어")
    await Page.evaluateWith(page, changeBrowserLanguage, "en-US")
    await root->Expect.target->Expect.attribute("lang", "ko")
    await choose(page, "화면 언어", "시스템 언어")
    await root->Expect.target->Expect.attribute("lang", "en")
  }),
)

verify(
  "preserves settings replaced by another window while audio preferences are open",
  withPage(async page => {
    await Page.goto(page, "/")
    await Page.role(page, "tab", "Audio")->Locator.click
    let raw = "version = 99\nprivate = true"
    await Page.evaluateWith(page, save, raw)
    await Locator.click(toggle(page, "Speech"))
    await text(page, storageWarning)
    await Expect.poll(() => Page.evaluate(page, stored))->Expect.pollSame(raw)
  }),
)
