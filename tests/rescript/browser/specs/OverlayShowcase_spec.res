open BrowserTest
module Host = SurfaceHostFixture
module Settings = BrowserSettingsFixture
type context
type imageData
type pixels
type metric = {width: float}
type fontSet
type face
type colorCounts = {grid: int, danger: int, safe: int}

@send external runFor: (Clock.clock, int) => promise<unit> = "runFor"
@send external textMatches: (matcher, RegExp.t) => promise<unit> = "toContainText"
@send external attributeMatches: (matcher, string, RegExp.t) => promise<unit> = "toHaveAttribute"
@send external pollGreater: (pollMatcher, 'number) => promise<unit> = "toBeGreaterThan"
@send external pollLess: (pollMatcher, 'number) => promise<unit> = "toBeLessThan"
@send external context: (node, @as("2d") _) => context = "getContext"
@send external image: (context, int, int, int, int) => imageData = "getImageData"
@get external pixels: imageData => pixels = "data"
@get external length: pixels => int = "length"
@get_index external channel: (pixels, int) => int = ""
@get external width: node => int = "width"
@get external height: node => int = "height"
@val @scope("document") external fonts: fontSet = "fonts"
@send external load: (fontSet, string) => promise<array<face>> = "load"
@val @scope("document") external newCanvas: @as("canvas") _ => node = "createElement"
@set external font: (context, string) => unit = "font"
@send external measure: (context, string) => metric = "measureText"
@new external jsError: string => exn = "Error"
@val @scope("globalThis") external bars: array<(int, float)> = "trainingBarWidths"
@val @scope("globalThis") external labels: array<string> = "timelineLabels"
@val external decimal: int => string = "String"
@val @scope("Math") external largest: (int, int) => int = "max"

let training = async page => {
  await Page.exactRole(page, "button", "Training replay")->Locator.click
  Page.role(page, "region", "Training replay")
}
let play = training => Locator.exactRole(training, "button", "Play")
let run = (page, time) => runFor(Clock.clock(page), time)
let send = (page, value) => Host.sendInput(page, Host.raw(value))

verify(
  "measures timeline frames acknowledged by the host during training",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    await Clock.install(page)
    await Page.goto(page, "/")
    await send(page, {"kind": "spikeCounts", "live": 0, "imported": 0})
    let training = await training(page)
    await play(training)->Locator.click
    let meter = Page.role(page, "region", "Timeline delivery")
    await meter->Locator.role("button", "Measure timeline for 5 seconds")->Locator.click
    await run(page, 5250)
    await meter
    ->Locator.byRole("status", {})
    ->Expect.target
    ->textMatches(/380 × 440 · [\d,]+ frames · [\d.]+ FPS/)
  }),
)

let observeBars: unit => unit = %raw(`() => {
  const samples = [];
  globalThis.trainingBarWidths = samples;
  const fill = CanvasRenderingContext2D.prototype.fillRect;
  CanvasRenderingContext2D.prototype.fillRect = function (x, y, width, height) {
    if (height === 2 && x === 6 && width > 0) samples.push([y, width]);
    return fill.call(this, x, y, width, height);
  };
}`)
let widths = () => bars
let digitWidths = async () => {
  let countdown = "600 14px \"Inter Tabular\""
  let faces = await load(fonts, countdown)
  let context = context(newCanvas())
  if faces->Array.length == 0 {
    throw(jsError("Countdown font is unavailable"))
  }
  font(context, countdown)
  ["111", "888"]->Array.map(digits => measure(context, digits).width)
}
verify(
  "interpolates the training bar between ticks and loads tabular digits",
  withPage(async page => {
    await Clock.install(page)
    await Page.init(page, observeBars)
    await Page.goto(page, "/")
    let training = await training(page)
    await play(training)->Locator.click
    await run(page, 3200)
    let widths = () => Page.evaluate(page, widths)
    await Expect.poll(async () => (await widths())->Array.length)->pollGreater(0)
    let count = (await widths())->Array.length
    await run(page, 85)
    let positions = Map.make()
    let samples = (await widths())->Array.slice(~start=count)
    samples->Array.forEach(((y, width)) => {
      let samples = positions->Map.get(y)->Option.getOr(Set.make())
      samples->Set.add(width)
      positions->Map.set(y, samples)
    })
    let maximum =
      positions
      ->Map.values
      ->Array.fromIterator
      ->Array.reduce(0, (maximum, samples) => largest(maximum, samples->Set.size))
    maximum->Expect.value->Expect.greater(2.0)
    let digits = await Page.evaluateAsync(page, digitWidths)
    Expect.equal(digits[0], digits[1])
  }),
)

let hearEffects: unit => unit = %raw(`() => {
  HTMLMediaElement.prototype.play = async function () {
    const file = new URL(this.src).pathname.split("/").at(-1);
    document.body.dataset.playedCues = [document.body.dataset.playedCues, file].filter(Boolean).join(" ");
  };
}`)
verify(
  "plays only the most urgent effect when one input emits several warnings",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    await Page.init(page, hearEffects)
    await Page.goto(page, "/")
    await Page.exactRole(page, "tab", "Audio")->Locator.click
    await Settings.chooseSetting(page, "Alert output", "Sound only")
    await Page.exactRole(page, "switch", "Speech")->Locator.click
    let source = "coincident-effects"
    await send(page, {"kind": "inputStarted", "sourceId": source})
    await send(
      page,
      {"kind": "zoneSnapshot", "sourceId": source, "sequence": 1, "elapsedMs": 0, "zoneId": "86"},
    )
    // One entry emits info, alarm and alert.
    await send(
      page,
      {
        "kind": "log",
        "sourceId": source,
        "sequence": 2,
        "elapsedMs": 10,
        "imported": false,
        "line": "[12:00:00.010] ChatLog 00:0038::rangbot overlay",
      },
    )
    await Page.locate(page, "body")
    ->Expect.target
    ->attributeMatches("data-played-cues", /^alarm-[\w-]+\.webm$/)
  }),
)

let readTraining: unit => unit = %raw(`() => {
  const labels = [];
  globalThis.timelineLabels = labels;
  const fill = CanvasRenderingContext2D.prototype.fillText;
  CanvasRenderingContext2D.prototype.fillText = function (text, ...args) {
    if (this.canvas.width === 380) {
      if (text === "Summerford Farms training") labels.length = 0;
      labels.push(text);
    }
    return fill.call(this, text, ...args);
  };
}`)
let duringSecondIteration = () => {
  let frame = labels
  let now = frame->Array.indexOf("Now")
  frame->Array.includes("Repeat 2 / 3") &&
  now > 0 &&
  frame->Array.slice(~start=0, ~end=now)->Array.includes("Move")
}
verify(
  "keeps the completed Summerford dodge above Now during the second iteration",
  withPage(async page => {
    await Clock.install(page)
    await Page.init(page, readTraining)
    await Page.goto(page, "/")
    let training = await training(page)
    let play = play(training)
    await play->Expect.target->Expect.enabled
    await play->Locator.press("Enter")
    await training->Locator.exactRole("button", "Pause")->Expect.target->Expect.visible
    await Clock.advance(page, 11500)
    await run(page, 800)
    await Expect.poll(() => Page.evaluate(page, duringSecondIteration))->Expect.pollSame(true)
  }),
)

let diagramColors = element => {
  let data = pixels(image(context(element), 0, 0, width(element), height(element)))
  let grid = ref(0)
  let danger = ref(0)
  let safe = ref(0)
  for pixel in 0 to length(data) / 4 - 1 {
    let index = pixel * 4
    switch (channel(data, index), channel(data, index + 1), channel(data, index + 2)) {
    | (37, 55, 62) => grid := grid.contents + 1
    | (239, 68, 68) => danger := danger.contents + 1
    | (134, 212, 187) => safe := safe.contents + 1
    | _ => ()
    }
  }
  ({grid: grid.contents, danger: danger.contents, safe: safe.contents}: colorCounts)
}
verify(
  "draws all three training diagram examples in order",
  withPage(async page => {
    await Clock.install(page)
    await Page.goto(page, "/")
    let training = await training(page)
    await training->Locator.exactRole("button", "Diagrams")->Locator.click
    let canvas = training->Locator.exactRole("img", "Alerts")->Locator.locate("canvas")
    let guidance = training->Locator.role("status", "Diagrams")
    let colors = () => Locator.evaluate(canvas, diagramColors)
    await Expect.poll(async () => (await colors()).grid)->pollGreater(1000)
    await guidance->Expect.target->Expect.text("Move to the northeast cell")
    await Clock.advance(page, 4000)
    await Expect.poll(async () => (await colors()).grid)->Expect.pollSame(0)
    await Expect.poll(async () => (await colors()).danger)->pollGreater(100)
    await guidance->Expect.target->Expect.text("Move south of the center")
    let sector = await colors()
    await Clock.advance(page, 4000)
    // The route has a smaller danger marker and adds a safe arrow.
    await Expect.poll(async () => (await colors()).danger)->pollLess(sector.danger)
    await Expect.poll(async () => (await colors()).safe)->pollGreater(sector.safe)
    await guidance->Expect.target->Expect.text("Go around the center on the right to A")
  }),
)

let observeShowcase: string => unit = %raw(`settings => {
  const labels = [];
  globalThis.timelineLabels = labels;
  const fill = CanvasRenderingContext2D.prototype.fillText;
  CanvasRenderingContext2D.prototype.fillText = function (text, ...args) {
    if (this.canvas.width === 380) labels.push(text);
    return fill.call(this, text, ...args);
  };
  localStorage.setItem("rangbot.settings", settings);
}`)
let showcaseColors = element => {
  let data = pixels(image(context(element), 0, 0, width(element), height(element)))
  let colors = Set.make()
  for pixel in 0 to length(data) / 4 - 1 {
    let index = pixel * 4
    let red = decimal(channel(data, index))
    let green = decimal(channel(data, index + 1))
    let blue = decimal(channel(data, index + 2))
    colors->Set.add(red ++ "," ++ green ++ "," ++ blue)
  }
  ["241,245,249", "255,224,138", "255,150,146", "134,212,187"]->Array.map(color =>
    colors->Set.has(color)
  )
}
let painted = prefix => labels->Array.some(label => label->String.startsWith(prefix))
verify(
  "renders Summerford candidates, concurrent colored alerts and an observed loop",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    let prefs = `version = 12
uiLanguage = "ko"
contentLanguage = "ko"
logLanguage = "ko"
speechEnabled = false
soundEnabled = false
overlayTimeline = true
overlayAlerts = true
overlayScale = 100
overlayStyle = "dark"
timelineDensity = "compact"
[triggerOptions]`
    await Page.initWith(page, observeShowcase, prefs)
    await Page.goto(page, "/")
    let sourceId = "showcase"
    let log = (line, sequence, elapsedMs) =>
      send(
        page,
        {
          "kind": "log",
          "sourceId": sourceId,
          "sequence": sequence,
          "elapsedMs": elapsedMs,
          "imported": false,
          "line": line,
        },
      )
    let echo = (text, sequence, elapsedMs) =>
      log("[12:00:00.000] ChatLog 00:0038::" ++ text, sequence, elapsedMs)
    let sequence = async surface => (await Host.surfaceFrame(page, surface)).sequence
    await send(page, {"kind": "inputStarted", "sourceId": sourceId})
    await log("[12:00:00.000] Territory 01:86:Middle La Noscea", 1, 0)
    await echo("여름여울 타임라인 시작", 2, 0)
    await Expect.poll(() => sequence(Timeline))->Expect.pollSame(2.0)
    (await Host.surfaceFrame(page, Timeline)).height->Expect.value->Expect.greater(400.0)
    await echo("여름여울 오버레이", 3, 100)
    await Expect.poll(() => sequence(Alerts))->Expect.pollSame(3.0)
    let colors = () => Locator.evaluate(Page.locate(page, "#native-alerts"), showcaseColors)
    await Expect.poll(colors)->Expect.pollEqual([true, true, true, true])
    await send(
      page,
      {
        "kind": "positionStatus",
        "surface": "alerts",
        "enabled": false,
        "size": {"width": 360, "height": 120},
      },
    )
    await Expect.poll(async () => (await Host.surfaceFrame(page, Alerts)).height)->Expect.pollSame(
      120.0,
    )
    // The shorter surface still fits both actionable alerts.
    await Expect.poll(async () => (await colors())->Array.slice(~start=1))->Expect.pollEqual([
      true,
      true,
      false,
    ])
    await step("observes the selected route, merge and next loop iteration", async () => {
      let saw = prefix =>
        Expect.poll(() => Page.evaluateWith(page, painted, prefix))->Expect.pollSame(true)
      await echo("여름여울 왼쪽", 4, 4200)
      await saw("왼쪽 경로 확정")
      await echo("여름여울 합류", 5, 6200)
      await echo("여름여울 반복", 6, 9200)
      await send(page, {"kind": "tick", "sourceId": sourceId, "sequence": 7, "elapsedMs": 11300})
      await Expect.poll(() => sequence(Timeline))->Expect.pollSame(7.0)
      await saw("반복 2 / 3")
    })
  }),
)
