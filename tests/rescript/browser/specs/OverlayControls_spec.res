open BrowserTest
module Settings = BrowserSettingsFixture
module Host = SurfaceHostFixture

type event
type eventTarget
type context
type mockSpeech = {"cancel": unit => unit, "speak": eventTarget => unit}
type stillFrame = {"pixels": string, "cleared": string, "offset": int}
@val external global: 'global = "globalThis"
@val @scope("Object") external define: ('global, string, 'property) => unit = "defineProperty"
@val @scope("Reflect") external set: ('global, string, 'value) => bool = "set"
@val external eventTarget: unknown = "EventTarget"
@new external event: string => event = "Event"
@send external dispatch: (eventTarget, event) => bool = "dispatchEvent"
@send external emit: (locator, string) => promise<unit> = "dispatchEvent"
@send external filter: (locator, {"hasText": string}) => locator = "filter"
@send external textContent: locator => promise<Null.t<string>> = "textContent"
@send external attribute: (locator, string) => promise<Null.t<string>> = "getAttribute"
@send external attributeMatches: (matcher, string, RegExp.t) => promise<unit> = "toHaveAttribute"
@send external pollGreater: (pollMatcher, 'value) => promise<unit> = "toBeGreaterThan"
@send external pollMatches: (pollMatcher, 'value) => promise<unit> = "toMatchObject"
@send external runFor: (Clock.clock, int) => promise<unit> = "runFor"
@send external url: node => string = "toDataURL"
@get external width: node => int = "width"
@get external height: node => int = "height"
@send external context: (node, @as("2d") _) => context = "getContext"
@send external erase: (context, int, int, int, int) => unit = "clearRect"
@val @scope("globalThis") external starts: int = "speechStarts"
@val @scope("globalThis") external cancellations: int = "speechCancellations"
@val @scope("globalThis") external surfaceMessages: array<string> = "surfaceMessages"
@val @scope("document") external documentElement: node = "documentElement"
@get external scrollWidth: node => int = "scrollWidth"
@val external innerWidth: int = "innerWidth"
@val external asNumber: 'value => int = "Number"

let openApp = async page => {
  await Host.installSurfaceHost(page, None)
  await Page.goto(page, "/")
}
let send = (page, value) => Host.sendInput(page, Host.raw(value))
let live = page => send(page, {"kind": "spikeCounts", "live": 0, "imported": 0})
let surface = (page, name) =>
  Page.role(page, "group", "Overlay to position")->Locator.exactRole("button", name)->Locator.click
let field = (page, name) => Page.role(page, "spinbutton", name)
let widthInput = page => field(page, "Window width")
let heightInput = page => field(page, "Window height")
let button = (page, name) => Page.role(page, "button", name)
let tab = (page, name) => Page.exactRole(page, "tab", name)->Locator.click
let cancel = page => Page.exactRole(page, "button", "Cancel")->Locator.click
let move = page => button(page, "Move / resize overlay")
let edit = async (locator, value) => {
  await Locator.fill(locator, value)
  await Locator.press(locator, "Tab")
}
let refresh = async page => {
  let _ = await Page.reload(page)
}
let selected = page =>
  Page.role(page, "img", "Example timeline and alert")->Locator.locate("canvas")
let bounds = (page, surface: Host.surface, enabled, width, height) =>
  send(
    page,
    {
      "kind": "positionStatus",
      "surface": surface,
      "enabled": enabled,
      "size": {"width": width, "height": height},
    },
  )
let bg = page => field(page, "Background opacity")
let train = async (page, name) => {
  await Page.exactRole(page, "button", name)->Locator.click
  Page.role(page, "region", name)
}
let demoControls = page => train(page, "Training replay")
let demoButton = (demo, name) => Locator.exactRole(demo, "button", name)
let demoText = (demo, name) => Locator.byText(demo, Label(name), {exact: true})
let run = (page, ms) => runFor(Clock.clock(page), ms)
let reports = (page, command) =>
  Expect.poll(() => Host.surfaceMessages(page))->Expect.pollContains(command)

[("Timeline", Host.Timeline, 380), ("Alerts", Host.Alerts, 560)]->Array.forEach(((
  name,
  target,
  defaultWidth,
)) => {
  verify(
    `commits ${name} bounds only when positioning finishes`,
    withPage(async page => {
      await openApp(page)
      await surface(page, name)
      await bounds(page, target, true, 700, 500)
      await edit(bg(page), "70")
      await send(
        page,
        {
          "kind": "positionStatus",
          "surface": target,
          "enabled": false,
          "size": {"width": 700, "height": 500},
          "position": {"left": 120, "top": 80},
        },
      )
      await refresh(page)
      await surface(page, name)
      await widthInput(page)->Expect.target->Expect.hasValue("700")
      await heightInput(page)->Expect.target->Expect.hasValue("500")
      await bg(page)->Expect.target->Expect.hasValue("70")
    }),
  )
  verify(
    `does not commit temporary ${name} bounds when another preference is saved`,
    withPage(async page => {
      await openApp(page)
      await live(page)
      await surface(page, name)
      await bounds(page, target, true, 700, 500)
      await edit(bg(page), "70")
      await cancel(page)
      await bounds(page, target, false, defaultWidth, 440)
      let expected = Int.toString(defaultWidth)
      await widthInput(page)->Expect.target->Expect.hasValue(expected)
      await refresh(page)
      await surface(page, name)
      await widthInput(page)->Expect.target->Expect.hasValue(expected)
      await bg(page)->Expect.target->Expect.hasValue("70")
    }),
  )
})

verify(
  "keeps the initial alert window position when only its width changes",
  withPage(async page => {
    await openApp(page)
    await live(page)
    await surface(page, "Alerts")
    await edit(widthInput(page), "640")
    await reports(page, "rangbot:position:alerts:set:430,30,640,440")
    await button(page, "Reset position and size")->Locator.click
    await reports(page, "rangbot:position:alerts:set:430,30,560,440")
    await widthInput(page)->Expect.target->Expect.hasValue("560")
  }),
)

verify(
  "updates preview bounds immediately for numeric and native window resizing",
  withPage(async page => {
    await openApp(page)
    let preview = selected(page)
    await edit(widthInput(page), "640")
    await preview->Expect.target->Expect.attribute("width", "640")
    await edit(heightInput(page), "520")
    await preview->Expect.target->Expect.attribute("height", "520")
    await bounds(page, Timeline, true, 700, 600)
    await preview->Expect.target->Expect.attribute("width", "700")
    await preview->Expect.target->Expect.attribute("height", "600")
  }),
)

verify(
  "toggles visibility without requesting a sample and saves independent window sizes",
  withPage(async page => {
    await openApp(page)
    let visibility = Page.exactRole(page, "switch", "Timeline")
    await Locator.click(visibility)
    await visibility->Expect.target->Expect.not->Expect.checked
    let messages = await Host.surfaceMessages(page)
    Expect.equal(
      messages->Array.some(message => message->String.startsWith("rangbot:surface-preview:")),
      false,
    )
    let width = Page.label(page, "Window width")
    let height = Page.label(page, "Window height")
    await Locator.fill(width, "640")
    await edit(height, "520")
    await surface(page, "Alerts")
    await width->Expect.target->Expect.hasValue("560")
    await edit(width, "700")
    await refresh(page)
    await width->Expect.target->Expect.hasValue("640")
    await height->Expect.target->Expect.hasValue("520")
    await surface(page, "Alerts")
    await width->Expect.target->Expect.hasValue("700")
  }),
)

verify(
  "runs and pauses Summerford without commands, then restores live presentation",
  withPage(async page => {
    await openApp(page)
    let demo = await demoControls(page)
    await demoText(demo, "00:00 / 00:30")->Expect.target->Expect.visible
    await demo->Locator.role("button", "Alert display")->Locator.click
    await Expect.poll(async () =>
      (await Host.surfaceFrame(page, Timeline)).height
    )->Expect.pollSame(440.0)
    await demoButton(demo, "Pause")->Locator.click
    let clock = Locator.locate(demo, "span.tabular-nums")
    let time = await textContent(clock)
    await Expect.poll(() => textContent(clock))->Expect.pollSame(time)
    await demo
    ->Locator.exactRole("img", "Timeline")
    ->Locator.locate("canvas")
    ->Expect.target
    ->Expect.attribute("height", "440")
    await demo->Locator.role("button", "End preview")->Locator.click
    await demo->Locator.byRole("img", {})->Expect.target->Expect.count(0)
  }),
)

let recordSpeech = () => {
  let cancel = ref(0)
  let speak = ref(0)
  set(global, "SpeechSynthesisUtterance", eventTarget)->ignore
  define(
    global,
    "speechSynthesis",
    {
      "configurable": true,
      "value": (
        {
          "cancel": () => {
            cancel := cancel.contents + 1
            set(global, "speechCancellations", cancel.contents)->ignore
          },
          "speak": utterance => {
            speak := speak.contents + 1
            set(global, "speechStarts", speak.contents)->ignore
            dispatch(utterance, event("start"))->ignore
          },
        }: mockSpeech
      ),
    },
  )
}
let demoSpeech = async page => {
  await Host.installSurfaceHost(page, None)
  await Page.init(page, recordSpeech)
  await Page.goto(page, "/")
  await demoControls(page)
}
let readStarts = () => asNumber(starts)
let readCancellations = () => asNumber(cancellations)
let pauseLate: node => unit = %raw(`button => {
  const read = performance.now.bind(performance);
  const pauseAt = performance.now() + 520;
  performance.now = () => pauseAt;
  try { button.dispatchEvent(new MouseEvent("click", { bubbles: true })); }
  finally { performance.now = read; }
}`)

verify(
  "delivers a speech cue crossed between the last training tick and pause exactly once",
  withPage(async page => {
    let clock = Clock.clock(page)
    await Clock.beginAt(clock, {"time": Clock.date("2026-01-01T00:00:00Z")})
    let demo = await demoSpeech(page)
    let speech = Locator.role(demo, "button", "Speech and sound")
    await speech->Expect.target->Expect.enabled
    await Clock.pause(clock, Clock.date("2026-01-01T00:01:00Z"))
    await emit(speech, "click")
    // The pause handler is the first callback past the 3 s cue.
    await demoButton(demo, "Pause")->Locator.evaluate(pauseLate)
    await run(page, 600)
    Expect.equal(await Page.evaluate(page, readStarts), 1)
    await demoButton(demo, "Play")->emit("click")
    await run(page, 200)
    Expect.equal(await Page.evaluate(page, readStarts), 1)
  }),
)

verify(
  "keeps demo speech independent of live reconnects and resets",
  withPage(async page => {
    let demo = await demoSpeech(page)
    await Locator.role(demo, "button", "Speech and sound")->Locator.click
    await Expect.poll(() => Page.evaluate(page, readStarts))->pollGreater(0)
    let before = await Page.evaluate(page, readCancellations)
    let source = "live-during-demo"
    await send(page, {"kind": "inputStarted", "sourceId": source})
    await send(page, {"kind": "sourceLost", "sourceId": source, "sequence": 1, "elapsedMs": 0})
    Expect.equal(await Page.evaluate(page, readCancellations), before)
  }),
)

let insideViewport = () => scrollWidth(documentElement) <= innerWidth
verify(
  "completes and restarts training with localized status on a narrow screen",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    await Page.resize(page, {width: 390, height: 844})
    await Clock.install(page)
    await Page.goto(page, "/")
    await tab(page, "Content language")
    await Settings.chooseSetting(page, "Encounter language", "한국어")
    await tab(page, "App settings")
    await Settings.chooseSetting(page, "Interface language", "한국어")
    await tab(page, "인카운터")
    await tab(page, "오버레이")
    let demo = await train(page, "훈련 재생")
    await step("complete and restart the training", async () => {
      let play = demoButton(demo, "재생")
      await Locator.click(play)
      await demoText(demo, "테스트 출력 중")->Expect.target->Expect.visible
      await Clock.advance(page, 30000)
      await demoText(demo, "재생 완료")->Expect.target->Expect.visible
      await demoText(demo, "00:30 / 00:30")->Expect.target->Expect.visible
      await demo
      ->Locator.byRole("status", {})
      ->filter({"hasText": "재생 완료"})
      ->Expect.target
      ->Expect.not
      ->Expect.containsText("00:30")
      await Locator.click(play)
      await demoText(demo, "재생 중")->Expect.target->Expect.visible
      await demoButton(demo, "일시정지")->Locator.click
    })
    await Locator.scroll(demo)
    await Expect.poll(() => Page.evaluate(page, insideViewport))->Expect.pollSame(true)
    await demoButton(demo, "미리보기 종료")->Locator.click
    await demoText(demo, "테스트 출력 중")->Expect.target->Expect.count(0)
  }),
)

let previewRequests = async page =>
  (await Host.surfaceMessages(page))
  ->Array.filter(message => message->String.startsWith("rangbot:surface-preview:"))
  ->Array.length
[("Audio", false), ("Diagnostics", true)]->Array.forEach(((leave, paused)) => {
  verify(
    `returns native overlays to live output when training leaves for ${leave}`,
    withPage(async page => {
      await Host.installSurfaceHost(page, None)
      await Clock.install(page)
      await Page.goto(page, "/")
      let demo = await demoControls(page)
      await step(
        "replace the short sample with training",
        async () => {
          await send(page, {"kind": "spikeCounts", "live": 1, "imported": 0})
          let sample = button(page, "Show in game")
          await Locator.click(sample)
          await demoButton(demo, "Full training")->Locator.click
          await sample->Expect.target->Expect.disabled
          await move(page)->Expect.target->Expect.disabled
        },
      )
      await Page.locate(page, "#native-timeline")
      ->Expect.target
      ->attributeMatches("data-frame", /"preview":true/)
      if paused {
        await demoButton(demo, "Pause")->Locator.click
      }
      let sourceId = "training-exit"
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
          "elapsedMs": 100,
          "imported": false,
          "line": "[12:00:00.000] ChatLog 00:0038::rangbot start",
        },
      )
      await tab(page, leave)
      await demo->Expect.target->Expect.count(0)
      await Expect.poll(() => Host.surfaceFrame(page, Timeline))->pollMatches({
        "sourceId": sourceId,
        "sequence": 2,
        "preview": false,
      })
      let count = await previewRequests(page)
      await Clock.advance(page, 2500)
      Expect.equal(await previewRequests(page), count)
      Expect.equal((await Host.surfaceFrame(page, Timeline)).preview, false)
    }),
  )
})

verify(
  "persists basic and advanced timeline settings across reloads",
  withPage(async page => {
    await Page.goto(page, "/")
    let advanced = button(page, "Advanced timeline settings")
    let combo = label => Page.role(page, "combobox", label)
    let precision = combo("Countdown decimals")
    await precision->Expect.target->Expect.hidden
    await Locator.click(advanced)
    let choices = [
      ("Timeline frame rate (FPS)", "30"),
      ("Timeline motion", "Reduced motion"),
      ("Countdown decimals", "Always"),
      ("Progress bar range (s)", "20"),
    ]
    for index in 0 to choices->Array.length - 1 {
      let (label, value) = choices->Array.getUnsafe(index)
      await Settings.chooseSetting(page, label, value)
    }
    let transitions = Page.role(page, "switch", "Show timeline transitions")
    await Locator.click(transitions)
    await transitions->Expect.target->Expect.not->Expect.checked
    await refresh(page)
    await Locator.click(advanced)
    for index in 0 to choices->Array.length - 1 {
      let (label, value) = choices->Array.getUnsafe(index)
      await combo(label)->Expect.target->Expect.text(value)
    }
    await transitions->Expect.target->Expect.not->Expect.checked
  }),
)

verify(
  "restores the last valid size and clears feedback when changing the target",
  withPage(async page => {
    await Page.goto(page, "/")
    let width = widthInput(page)
    let hint = Page.byText(page, Pattern(/Enter a width/), {})
    await edit(width, "1")
    await width->Expect.target->Expect.hasValue("380")
    await hint->Expect.target->Expect.visible
    await Page.role(page, "group", "Overlay to position")
    ->Locator.role("button", "Alerts")
    ->Locator.click
    await width->Expect.target->Expect.hasValue("560")
    await hint->Expect.target->Expect.count(0)
  }),
)

verify(
  "releases the pending move when the window is unavailable",
  withPage(async page => {
    await openApp(page)
    await live(page)
    let move = move(page)
    await Locator.click(move)
    await move->Expect.target->Expect.disabled
    await send(page, {"kind": "positionStatus", "surface": "timeline", "enabled": false})
    await send(page, {"kind": "overlayStatus", "ok": false})
    await move->Expect.target->Expect.enabled
  }),
)

["rangbot:surface-preview:alerts", "rangbot:surface-clear:timeline"]->Array.forEach(command => {
  verify(
    `reports a partial training host failure for ${command}`,
    withPage(async page => {
      await Host.installSurfaceHost(page, Some(command))
      await Page.goto(page, "/")
      let demo = await demoControls(page)
      await demoButton(demo, "Play")->Locator.click
      await demoButton(demo, "End preview")->Locator.click
      await demo->Locator.byRole("alert", {})->Expect.target->Expect.visible
      (await Host.surfaceMessages(page))
      ->Expect.value
      ->Expect.contains("rangbot:surface-clear:alerts")
    }),
  )
})

let clearPausedFrame = (canvas): stillFrame => {
  let before = url(canvas)
  erase(context(canvas), 0, 0, width(canvas), height(canvas))
  {"pixels": before, "cleared": url(canvas), "offset": surfaceMessages->Array.length}
}
verify(
  "republishes a paused training frame when the host lease has expired",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    await Clock.install(page)
    await Page.goto(page, "/")
    let demo = await demoControls(page)
    await demoButton(demo, "Full training")->Locator.click
    await demoButton(demo, "Pause")->Locator.click
    await run(page, 300)
    let timeline = Page.locate(page, "canvas#native-timeline[data-frame]")
    let paused = await Locator.evaluate(timeline, clearPausedFrame)
    Expect.equal(paused["pixels"] == paused["cleared"], false)
    await Clock.advance(page, 5000)
    await run(page, 300)
    await Expect.poll(() =>
      Locator.evaluateWith(timeline, (canvas, pixels) => url(canvas) == pixels, paused["pixels"])
    )->Expect.pollSame(true)
    let messages = (await Host.surfaceMessages(page))->Array.slice(~start=paused["offset"])
    let renewal = messages->Array.indexOf("rangbot:surface-preview:timeline")
    let frame = (await attribute(timeline, "data-frame"))->Null.toOption->Option.getOrThrow
    renewal->Expect.value->Expect.atLeast(0)
    messages
    ->Array.indexOf("rangbot:surface:" ++ frame)
    ->Int.toFloat
    ->Expect.value
    ->Expect.greater(Int.toFloat(renewal))
    await demoButton(demo, "Play")->Expect.target->Expect.enabled
  }),
)

verify(
  "locks geometry until the host confirms a cancellation requested before the move starts",
  withPage(async page => {
    await openApp(page)
    await live(page)
    let width = widthInput(page)
    await move(page)->Locator.click
    await cancel(page)
    (await Host.surfaceMessages(page))->Expect.value->Expect.contains("rangbot:position:cancel")
    await width->Expect.target->Expect.disabled
    await bounds(page, Timeline, true, 700, 440)
    await button(page, "Finish positioning")->Expect.target->Expect.disabled
    await width->Expect.target->Expect.disabled
    await bounds(page, Timeline, false, 380, 440)
    await width->Expect.target->Expect.enabled
    await width->Expect.target->Expect.hasValue("380")
  }),
)

verify(
  "attributes failed placement commands to the affected window",
  withPage(async page => {
    await Host.installSurfaceHost(page, Some("rangbot:position:set:30,30,380,440"))
    await Page.goto(page, "/")
    await live(page)
    await move(page)->Locator.click
    let warning = Page.byText(page, Pattern(/The saved overlay position is unavailable/), {})
    await warning->Expect.target->Expect.containsText("Timeline")
    (await Host.surfaceMessages(page))
    ->Expect.value
    ->Expect.valueNot
    ->Expect.contains("rangbot:position:on")
    await send(page, {"kind": "overlayStatus", "ok": true})
    await warning->Expect.target->Expect.visible
    await send(page, {"kind": "positionRestore", "surface": "timeline", "ok": true})
    await warning->Expect.target->Expect.count(0)
  }),
)

verify(
  "reconnect restores resized windows and skips a surface being positioned",
  withPage(async page => {
    await openApp(page)
    await live(page)
    await surface(page, "Alerts")
    await edit(widthInput(page), "640")
    await reports(page, "rangbot:position:alerts:set:430,30,640,440")
    await refresh(page)
    await surface(page, "Alerts")
    await widthInput(page)->Expect.target->Expect.hasValue("640")
    await send(
      page,
      {
        "kind": "positionStatus",
        "surface": "timeline",
        "enabled": false,
        "position": {"left": 120, "top": 80},
        "size": {"width": 380, "height": 440},
      },
    )
    await bounds(page, Timeline, true, 700, 500)
    await send(page, {"kind": "inputStarted", "sourceId": "reconnect"})
    await reports(page, "rangbot:position:alerts:set:430,30,640,440")
    let messages = await Host.surfaceMessages(page)
    Expect.equal(
      messages->Array.some(text => text->String.startsWith("rangbot:position:set:")),
      false,
    )
  }),
)
