open BrowserTest
module Host = SurfaceHostFixture
module Settings = BrowserSettingsFixture
base(BrowserServers.sourceUrl)

type route
type url
type query
type wait
type canvasContext
type pixelImage
type pixels
type event
type timer = int
type payload = {"data": unknown}
@send external intercept: (page, url => bool, route => promise<unit>) => promise<unit> = "route"
@send
external fulfill: (route, {"contentType": string, "body": string}) => promise<unit> = "fulfill"
@get external pathname: url => string = "pathname"
@get external parameters: url => query = "searchParams"
@send external has: (query, string) => bool = "has"
@send external attribute: (locator, string) => promise<Null.t<string>> = "getAttribute"
@send external waitFor: (page, unit => bool) => promise<wait> = "waitForFunction"
@module("@playwright/test") @scope("expect")
external pollFor: (unit => promise<'value>, {"timeout": int}) => pollMatcher = "poll"
@send external pollGreater: (pollMatcher, 'number) => promise<unit> = "toBeGreaterThan"
@send external matchObject: (valueMatcher, 'expected) => unit = "toMatchObject"
@send external dataUrl: node => string = "toDataURL"
@get external width: node => int = "width"
@get external height: node => int = "height"
@send external context: (node, @as("2d") _) => canvasContext = "getContext"
@send external image: (canvasContext, int, int, int, int) => pixelImage = "getImageData"
@get external pixels: pixelImage => pixels = "data"
@send external some: (pixels, (int, int) => bool) => bool = "some"
@send external filter: (pixels, (int, int) => bool) => pixels = "filter"
@get external length: pixels => int = "length"
@val @scope("Array") external asArray: pixels => array<int> = "from"
@val external global: 'global = "globalThis"
@val @scope("Reflect") external set: ('global, string, 'value) => bool = "set"
@val @scope("document") external byId: string => node = "getElementById"
@get external dataset: node => dict<string> = "dataset"
@val external interval: (unit => unit, int) => timer = "setInterval"
@val external clearTimer: timer => unit = "clearInterval"
@val @scope("globalThis") external heartbeat: option<timer> = "keepInputAlive"
@val @scope("globalThis") external decodeWaiting: option<bool> = "decodeWaiting"
@val @scope("globalThis") external readCount: int = "alertReads"
@val @scope("globalThis") external paintCount: int = "timelinePaints"
@val external later: (unit => unit, int) => unit = "setTimeout"
@val external dispatch: event => bool = "dispatchEvent"
@new external customEvent: (string, {"detail": 'data}) => event = "CustomEvent"
@new external event: string => event = "Event"
@new external message: (@as("message") _, payload) => event = "MessageEvent"

let sourceId = "fixture"
let path = "/tests/browser/live-overlay.html"
let send = (page, data) => Host.sendInput(page, Host.raw(data))
let cast = seconds =>
  `[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:${Int.toString(
      seconds,
    )}:0:0:0:0`
let log = (page, line, sequence, time) =>
  send(
    page,
    {
      "kind": "log",
      "sourceId": sourceId,
      "sequence": sequence,
      "elapsedMs": time,
      "imported": false,
      "line": line,
    },
  )
let tick = (page, sequence, time) =>
  send(page, {"kind": "tick", "sourceId": sourceId, "sequence": sequence, "elapsedMs": time})
let initiate = async page => {
  await send(page, {"kind": "inputStarted", "sourceId": sourceId})
  await log(page, "[12:00:00.000] Territory 01:123:Example", 1, 0)
  await log(page, cast(1), 2, 0)
  await tick(page, 3, 1000)
}
let sequence = async (page, surface) => (await Host.surfaceFrame(page, surface)).sequence
let start = async (page, ~query="", ()) => {
  await Host.installSurfaceHost(page, None)
  await Page.goto(page, path ++ query)
  await initiate(page)
  await Expect.poll(() => sequence(page, Alerts))->Expect.pollSame(3.0)
}
let keepAlive = () => {
  // Keep the host stream alive during long styling assertions.
  let sequence = ref(4)
  let timer = interval(() => {
    let next = sequence.contents
    dispatch(
      message({
        "data": Host.raw({
          "kind": "tick",
          "sourceId": "fixture",
          "sequence": next,
          "elapsedMs": 1000 + (next - 3) * 250,
        }),
      }),
    )->ignore
    sequence := next + 1
  }, 250)
  set(global, "keepInputAlive", timer)->ignore
}
let stopHeartbeat = () =>
  switch heartbeat {
  | Some(timer) => clearTimer(timer)
  | None => ()
  }
let keepInputAlive = page => Page.evaluate(page, keepAlive)
let canvas = (page, surface) => Page.locate(page, "#native-" ++ Host.surfaceName(surface))
let read = element => {
  let width = width(element)
  let height = height(element)
  let data = pixels(image(context(element), 0, 0, width, height))
  {
    "width": width,
    "height": height,
    "opaque": some(data, (alpha, index) => mod(index, 4) == 3 && alpha > 0),
    "green": length(filter(data, (value, index) => mod(index, 4) == 1 && value == 212)),
  }
}
let bitmap = (page, surface) => canvas(page, surface)->Locator.evaluate(read)
let imageUrl = (page, surface) =>
  canvas(page, surface)->Locator.evaluate(element => dataUrl(element))
let diagnostics = page => Page.exactRole(page, "tab", "Diagnostics")->Locator.click
let pluginLog = page => Page.exactRole(page, "tab", "Plugin Log")->Locator.click
let scene = "Center circle; triangle left, image right"

verify(
  "shows live input preparation errors with the encounter ID and cause",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    await Page.goto(page, path ++ "?invalid-content")
    await diagnostics(page)
    await pluginLog(page)
    await Page.text(page, "Could not prepare live input.")->Expect.target->Expect.visible
    await Page.text(page, "primary: Encounter trigger IDs must be nonempty and unique")
    ->Expect.target
    ->Expect.visible
  }),
)

verify(
  "opens the app and reports an invalid settings encounter timeline in source mode",
  withPage(async page => {
    await Host.installSurfaceHost(page, None)
    await intercept(
      page,
      url => pathname(url)->String.endsWith("/r12s/timeline.kdl") && parameters(url)->has("raw"),
      route =>
        fulfill(
          route,
          {"contentType": "text/javascript", "body": "export default \"broken-kdl\";"},
        ),
    )
    await Page.goto(page, "/")
    await Page.exactRole(page, "heading", "Rangbot")->Expect.target->Expect.visible
    await diagnostics(page)
    await pluginLog(page)
    await Page.text(page, "dt-raid-r12s: Expected one timeline root")->Expect.target->Expect.visible
  }),
)

verify(
  "streams independent timeline and instruction surfaces without PNG encoding",
  withPage(async page => {
    await start(page, ())
    (await bitmap(page, Timeline))->Expect.value->matchObject({"width": 380, "opaque": true})
    let alerts = await bitmap(page, Alerts)
    alerts->Expect.value->matchObject({"width": 560, "opaque": true})
    alerts["green"]->Expect.value->Expect.greater(100.0)
    let messages = await Host.surfaceMessages(page)
    Expect.equal(
      messages->Array.some(message =>
        message->String.startsWith("rangbot:overlay:") || message->String.includes("\"image\":")
      ),
      false,
    )
    await send(page, {"kind": "sourceLost", "sourceId": sourceId, "sequence": 4, "elapsedMs": 1001})
    await Expect.poll(async () => (await bitmap(page, Timeline))["opaque"])->Expect.pollSame(false)
    await Expect.poll(async () => (await bitmap(page, Alerts))["opaque"])->Expect.pollSame(false)
  }),
)

verify(
  "preserves live surfaces across duplicate starts and malformed replies from a previous source",
  withPage(async page => {
    await start(page, ())
    await send(page, {"kind": "inputStarted", "sourceId": sourceId})
    await send(
      page,
      {
        "kind": "positionQueryResult",
        "sourceId": "previous",
        "sequence": 4,
        "elapsedMs": 1001,
        "payload": "{",
      },
    )
    await tick(page, 4, 1100)
    await Expect.poll(() => sequence(page, Timeline))->Expect.pollSame(4.0)
    (await bitmap(page, Timeline))->Expect.value->matchObject({"opaque": true})
    let alerts = await bitmap(page, Alerts)
    alerts["green"]->Expect.value->Expect.greater(100.0)
    await diagnostics(page)
    await Page.text(page, scene)->Expect.target->Expect.visible
  }),
)

verify(
  "animates timers between observations without advancing engine delivery",
  withPage(async page => {
    await start(page, ())
    let before = await imageUrl(page, Timeline)
    await Expect.poll(() => imageUrl(page, Timeline))->Expect.pollNot->Expect.pollSame(before)
    Expect.equal(await sequence(page, Timeline), 3.0)
    await Expect.poll(async () => {
      let messages = await Host.surfaceMessages(page)
      messages
      ->Array.filter(
        message =>
          message->String.startsWith("rangbot:surface:") &&
            message->String.includes("\"sequence\":3"),
      )
      ->Array.length
    })->pollGreater(6)
    await diagnostics(page)
    await Page.text(page, scene)->Expect.target->Expect.visible
  }),
)

let observeReads: unit => unit = %raw(`() => {
  const read = CanvasRenderingContext2D.prototype.getImageData;
  globalThis.alertReads = 0;
  CanvasRenderingContext2D.prototype.getImageData = function (...args) {
    if (this.canvas.width === 560) globalThis.alertReads++;
    return read.apply(this, args);
  };
}`)
let reads = () => readCount

verify(
  "refreshes static alert validity without reading its pixels again",
  withPage(async page => {
    await start(page, ())
    let initial = await Host.surfaceFrame(page, Alerts)
    await Page.evaluate(page, observeReads)
    await keepInputAlive(page)
    await Expect.poll(() => sequence(page, Alerts))->pollGreater(3.0)
    (await Host.surfaceFrame(page, Alerts)).frameId->Expect.value->Expect.greater(initial.frameId)
    Expect.equal(await Page.evaluate(page, reads), 0)
    // The unchanged image must still expire at its deadline.
    await pollFor(
      async () => (await Host.surfaceFrame(page, Alerts)).height,
      {"timeout": 8000},
    )->Expect.pollSame(1.0)
  }),
)

verify(
  "updates the clock and checkpoint after the last timeline row disappears",
  withPage(async page => {
    await start(page, ())
    await tick(page, 4, 30000)
    await Expect.poll(() => sequence(page, Timeline))->Expect.pollSame(4.0)
    let before = await imageUrl(page, Timeline)
    await tick(page, 5, 31000)
    await Expect.poll(() => sequence(page, Timeline))->Expect.pollSame(5.0)
    await Expect.poll(() => imageUrl(page, Timeline))->Expect.pollNot->Expect.pollSame(before)
    Expect.equal((await Host.surfaceFrame(page, Timeline)).height, 440.0)
  }),
)

let holdNewDecode: unit => unit = %raw(`() => {
  const original = HTMLImageElement.prototype.decode;
  HTMLImageElement.prototype.decode = async function () {
    if (globalThis.holdDecode === true) {
      globalThis.decodeWaiting = true;
      await new Promise(resolve => addEventListener("finish-image", resolve, { once: true }));
    }
    await original.call(this);
  };
}`)
let blockImage = inputs => {
  set(global, "holdDecode", true)->ignore
  inputs->Array.forEach(data => dispatch(message({"data": data}))->ignore)
}
let waitForImage = () => decodeWaiting === Some(true)
let unholdImage = () => {
  set(global, "holdDecode", false)->ignore
  dispatch(event("finish-image"))->ignore
}

verify(
  "redraws after a cancelled decode even when the visible alert returns to its cached state",
  withPage(async page => {
    await Page.init(page, holdNewDecode)
    await start(page, ~query="?transient", ())
    let initial = await imageUrl(page, Alerts)
    // Both observations arrive in the same task before the new frame starts decoding.
    await Page.evaluateWith(
      page,
      blockImage,
      [
        Host.raw({
          "kind": "positionStatus",
          "surface": "alerts",
          "enabled": false,
          "size": {"width": 600, "height": 440},
        }),
        Host.raw({
          "kind": "log",
          "sourceId": sourceId,
          "sequence": 4,
          "elapsedMs": 1001,
          "imported": false,
          "line": "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCE:Test:40000001:Boss:1:0:0:0:0",
        }),
      ],
    )
    let _ = await waitFor(page, waitForImage)
    await Host.sendInputs(
      page,
      [
        Host.raw({
          "kind": "positionStatus",
          "surface": "alerts",
          "enabled": false,
          "size": {"width": 560, "height": 440},
        }),
        Host.raw({"kind": "tick", "sourceId": sourceId, "sequence": 5, "elapsedMs": 2000}),
      ],
    )
    await Page.evaluate(page, unholdImage)
    await Expect.poll(() => sequence(page, Alerts))->Expect.pollSame(5.0)
    Expect.equal((await Host.surfaceFrame(page, Alerts)).width, 560.0)
    (await imageUrl(page, Alerts))->Expect.value->Expect.same(initial)
  }),
)

let backdrop = element =>
  asArray(pixels(image(context(element), 1, 1, 1, 1)))->Array.slice(~start=0, ~end=3)
verify(
  "scales content inside fixed surfaces and changes only timeline theme",
  withPage(async page => {
    await start(page, ())
    await keepInputAlive(page)
    await Settings.chooseSetting(page, "Text and icon scale", "125%")
    await Expect.poll(async () => (await Host.surfaceFrame(page, Timeline)).width)->Expect.pollSame(
      380.0,
    )
    await Expect.poll(async () => (await Host.surfaceFrame(page, Alerts)).width)->Expect.pollSame(
      560.0,
    )
    // Use opaque background pixels to avoid alpha rounding in the RGB comparison.
    let control = Page.role(page, "spinbutton", "Background opacity")
    await control->Locator.fill("100")
    await control->Locator.press("Tab")
    await Settings.chooseSetting(page, "Overlay style", "Dark")
    await Expect.poll(() => Locator.evaluate(canvas(page, Timeline), backdrop))->Expect.pollEqual([
      17,
      22,
      28,
    ])
  }),
)

let currentFrame = () => {
  // Read the baseline before holding acknowledgements in the same task.
  let frame = dataset(byId("native-timeline"))->Dict.get("frame")
  set(global, "holdSurfaceAck", true)->ignore
  frame
}
let accept = (frame: Host.descriptor) => {
  set(global, "holdSurfaceAck", false)->ignore
  dispatch(
    customEvent(
      "native-ack",
      {
        "detail": {
          "kind": "surfacePresented",
          "surface": frame.surface,
          "frameId": frame.frameId,
          "ok": true,
        },
      },
    ),
  )->ignore
}
let watchFrame = page => Expect.poll(() => attribute(canvas(page, Timeline), "data-frame"))

verify(
  "waits for each surface acknowledgement without accumulating frames",
  withPage(async page => {
    await start(page, ())
    let held = await Page.evaluate(page, currentFrame)
    await watchFrame(page)->Expect.pollNot->Expect.pollSame(held)
    let pending = await Host.surfaceFrame(page, Timeline)
    await log(page, cast(5), 4, 1200)
    await tick(page, 5, 2200)
    Expect.equal((await Host.surfaceFrame(page, Timeline)).frameId, pending.frameId)
    await Page.evaluateWith(page, accept, pending)
    await Expect.poll(() => sequence(page, Timeline))->Expect.pollSame(5.0)
  }),
)

let holdAndObserve: unit => string = %raw(`() => {
  const frame = document.getElementById("native-timeline").dataset.frame;
  const original = CanvasRenderingContext2D.prototype.fillText;
  globalThis.timelinePaints = 0;
  CanvasRenderingContext2D.prototype.fillText = function (text, ...args) {
    if (text === "Incoming attack") globalThis.timelinePaints++;
    return original.call(this, text, ...args);
  };
  globalThis.holdSurfaceAck = "timeline";
  return frame;
}`)
let observedPaint = async () => {
  let before = paintCount
  await Promise.make((resolve, _reject) => later(() => resolve(), 200))
  (before, paintCount)
}

verify(
  "does not repaint a canvas while the host is still reading its previous frame",
  withPage(async page => {
    await start(page, ())
    let previous = await Page.evaluate(page, holdAndObserve)
    await watchFrame(page)->Expect.pollNot->Expect.pollSame(previous)
    let (before, after) = await Page.evaluateAsync(page, observedPaint)
    Int.toFloat(after)->Expect.value->Expect.greater(0.0)
    Expect.equal(after, before)
  }),
)

verify(
  "uses each content catalog and clears only reset content",
  withPage(async page => {
    await start(page, ~query="?multiple", ())
    await diagnostics(page)
    await Page.text(page, scene)->Expect.target->Expect.visible
    let watcher = Page.text(page, "Field watcher: stay clear")
    await watcher->Expect.target->Expect.visible
    await log(page, "[12:00:00.000] ChatLog 00:0038::clearSecondary", 4, 1100)
    await watcher->Expect.target->Expect.count(0)
    await Page.text(page, scene)->Expect.target->Expect.visible
  }),
)

verify(
  "keeps dynamic alert diagrams under their own messages",
  withPage(async page => {
    await start(page, ~query="?dynamic", ())
    await log(page, cast(3), 4, 1001)
    await tick(page, 5, 2001)
    await log(page, cast(5), 6, 2002)
    await tick(page, 7, 3002)
    await diagnostics(page)
    await Page.byText(page, Label("Move left"), {exact: true})->Expect.target->Expect.visible
    await Page.byText(page, Label("Move right"), {exact: true})->Expect.target->Expect.visible
    await Expect.poll(() => sequence(page, Alerts))->Expect.pollSame(7.0)
    (await bitmap(page, Alerts))["height"]->Expect.value->Expect.greater(330.0)
  }),
)

verify(
  "keeps diagram space independent of a crowded timeline",
  withPage(async page => {
    await start(page, ~query="?crowded", ())
    (await bitmap(page, Timeline))["height"]->Expect.value->Expect.greater(190.0)
    (await bitmap(page, Alerts))["green"]->Expect.value->Expect.greater(100.0)
  }),
)

let holdAlerts = () => set(global, "holdSurfaceAck", "alerts")->ignore
verify(
  "clears a timed-out surface while the other surface keeps animating",
  withPage(async page => {
    await start(page, ())
    await Page.evaluate(page, holdAlerts)
    await keepInputAlive(page)
    await Expect.poll(() => Host.surfaceMessages(page))->Expect.pollContains(
      "rangbot:surface-clear:alerts",
    )
    Expect.equal((await bitmap(page, Alerts))["opaque"], false)
    Expect.equal((await bitmap(page, Timeline))["opaque"], true)
    await Page.evaluate(page, stopHeartbeat)
  }),
)

let rejectDecode: unit => unit = %raw(`() => {
  HTMLImageElement.prototype.decode = async function () { throw new Error("Decode failed"); };
}`)
verify(
  "keeps alert text when an instruction image fails to decode",
  withPage(async page => {
    await Page.init(page, rejectDecode)
    await start(page, ())
    let pixels = await bitmap(page, Alerts)
    pixels->Expect.value->matchObject({"opaque": true})
    Expect.equal(pixels["height"], 440)
    await diagnostics(page)
    await Page.text(page, scene)->Expect.target->Expect.visible
  }),
)

let deferDecode: unit => unit = %raw(`() => {
  const original = HTMLImageElement.prototype.decode;
  HTMLImageElement.prototype.decode = async function () {
    if (globalThis.decodeReleased !== true) {
      await new Promise(resolve => addEventListener("finish-image", resolve, { once: true }));
    }
    await original.call(this);
  };
}`)
let releaseDecode = () => {
  set(global, "decodeReleased", true)->ignore
  dispatch(event("finish-image"))->ignore
}
[sourceId, "previous"]->Array.forEach(lossSource => {
  verify(
    `handles decoding after loss from ${lossSource}`,
    withPage(async page => {
      await Host.installSurfaceHost(page, None)
      await Page.init(page, deferDecode)
      await Page.goto(page, path)
      await initiate(page)
      await send(
        page,
        {"kind": "sourceLost", "sourceId": lossSource, "sequence": 4, "elapsedMs": 1001},
      )
      await Page.evaluate(page, releaseDecode)
      if lossSource == sourceId {
        await Expect.poll(
          async () => {
            let messages = await Host.surfaceMessages(page)
            messages->Array.some(
              message =>
                message->String.startsWith("rangbot:surface:") &&
                message->String.includes("\"surface\":\"alerts\"") &&
                message->String.includes("\"sequence\":3"),
            )
          },
        )->Expect.pollSame(false)
      } else {
        await Expect.poll(() => sequence(page, Alerts))->Expect.pollSame(3.0)
      }
    }),
  )
})
