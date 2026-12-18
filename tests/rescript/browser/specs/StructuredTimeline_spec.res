open BrowserTest
module Settings = BrowserSettingsFixture
module Host = SurfaceHostFixture

type event
type utterance
type callback = event => unit
type global
@val external global: global = "globalThis"
@val @scope("Object") external define: (global, string, 'property) => unit = "defineProperty"
@val @scope("globalThis") external messages: array<string> = "structuredMessages"
@val @scope("globalThis") external spoken: array<string> = "structuredSpoken"
@val external string: 'input => string = "String"
@val external soon: (unit => unit) => unit = "queueMicrotask"
@send external dispatch: (utterance, event) => bool = "dispatchEvent"
@get external text: utterance => string = "text"
@new external event: string => event = "Event"
@val external listen: (string, callback) => unit = "addEventListener"
@val external unlisten: (string, callback) => unit = "removeEventListener"
@val @scope("Reflect") external set: (global, string, 'value) => bool = "set"

let install = () => {
  let recorded = []
  let utterances = []
  set(global, "structuredMessages", recorded)->ignore
  set(global, "structuredSpoken", utterances)->ignore
  define(
    global,
    "speechSynthesis",
    {
      "configurable": true,
      "value": {
        "cancel": () => (),
        "speak": utterance => {
          utterances->Array.push(text(utterance))->ignore
          soon(() => dispatch(utterance, event("end"))->ignore)
        },
      },
    },
  )
  define(
    global,
    "chrome",
    {
      "configurable": true,
      "value": {
        "webview": {
          "addEventListener": (kind, handler) => listen(kind, handler),
          "postMessage": message => recorded->Array.push(message)->ignore,
          "removeEventListener": (kind, handler) => unlisten(kind, handler),
        },
      },
    },
  )
}
let readMessages = () => string(messages)
let readSpoken = () => string(spoken)
let source = "/tests/browser/structured-timeline.html"
let exact = (page, text) => Page.byText(page, Label(text), {exact: true})
let tab = (page, label) => Page.exactRole(page, "tab", label)->Locator.click
let diagnostics = page => tab(page, "Diagnostics")
let pluginLog = page => Page.role(page, "tab", "Plugin Log")->Locator.click
let rows = page => Page.role(page, "list", "Live timeline")
let row = (rows, label) => Locator.byText(rows, Label(label), {exact: true})
let send = (page, input) => Host.sendInput(page, Host.raw(input))
let start = async (page, sourceId) => {
  await send(page, {"kind": "inputStarted", "sourceId": sourceId})
  await send(
    page,
    {"kind": "zoneSnapshot", "elapsedMs": 0, "sequence": 1, "sourceId": sourceId, "zoneId": "123"},
  )
}
let record = (page, sourceId, sequence, elapsedMs, line) =>
  send(
    page,
    {
      "kind": "log",
      "imported": false,
      "line": line,
      "sequence": sequence,
      "elapsedMs": elapsedMs,
      "sourceId": sourceId,
    },
  )
let echo = (page, sourceId, sequence, elapsedMs, text) =>
  record(page, sourceId, sequence, elapsedMs, "[12:00:00.000] ChatLog 00:0038::" ++ text)
let tick = (page, sourceId, sequence, elapsedMs) =>
  send(page, {"kind": "tick", "sequence": sequence, "elapsedMs": elapsedMs, "sourceId": sourceId})
let startSubscription = page =>
  Expect.poll(() => Page.evaluate(page, readMessages))->Expect.pollContains(
    "\"text\":\"start-structured\"",
  )

base(BrowserServers.sourceUrl)
beforeEach(withPage(page => Page.init(page, install)))

[(false, false), (false, true), (true, false)]->Array.forEach(((alternate, sparse)) => {
  let label = `renders structured host input (alternate: ${Bool.toString(
      alternate,
    )}, sparse cue: ${Bool.toString(sparse)})`
  verify(
    label,
    withPage(async page => {
      await Page.goto(page, source ++ "?branch=1&alternate=" ++ Bool.toString(alternate))
      await diagnostics(page)
      await Page.exactRole(page, "heading", "Rangbot")
      ->Expect.target
      ->Expect.css("font-family", Pattern(/Inter Variable/))
      await startSubscription(page)
      let sourceId = "structured-browser"
      let echo = (sequence, at, text) => echo(page, sourceId, sequence, at, text)
      let tick = (sequence, at) => tick(page, sourceId, sequence, at)
      let row = row(rows(page), _)
      let branchNotice = exact(page, "Branch scope active")
      let spoken = () => Page.evaluate(page, readSpoken)
      await step(
        "Start the timeline and select a branch",
        async () => {
          await start(page, sourceId)
          await echo(2, 0, "start-structured")
          await row("Opening attack")->Expect.target->Expect.visible
          await tick(3, 1500)
          await exact(page, "Opening soon")->Expect.target->Expect.visible
          await echo(4, 3000, "left-structured")
          await row("Left attack")->Expect.target->Expect.visible
        },
      )
      await step(
        "Cancel pending or active work at the merge",
        async () => {
          if sparse {
            // Advance across the cue time and cancellation in one frame.
            await tick(5, 3500)
            await branchNotice->Expect.target->Expect.count(0)
          } else {
            await tick(5, 4000)
            await branchNotice->Expect.target->Expect.visible
            await Expect.poll(spoken)->Expect.pollContains("Branch scope active")
          }
          await echo(6, 6000, "merge-structured")
          await branchNotice->Expect.target->Expect.count(0)
          await tick(7, 7500)
          await exact(page, "Left soon")->Expect.target->Expect.count(0)
          if sparse {
            await Expect.poll(spoken)->Expect.pollNot->Expect.pollContains("Branch scope active")
          }
        },
      )
      await step(
        "Translate, reset and restart the timeline",
        async () => {
          await echo(8, 8000, "cycle-structured")
          await tick(9, 10000)
          await exact(page, "Pulse soon")->Expect.target->Expect.visible
          await tab(page, "Encounter")
          await tab(page, "Content language")
          await Settings.chooseSetting(page, "Encounter language", "한국어")
          await diagnostics(page)
          await exact(page, "곧 파동")->Expect.target->Expect.visible
          await echo(10, 10000, "wipe-structured")
          await row("파동")->Expect.target->Expect.count(0)
          await exact(page, "곧 파동")->Expect.target->Expect.count(0)
          await echo(11, 11000, "start-structured")
          await tick(12, 16000)
          await pluginLog(page)
          await Page.byText(
            page,
            Label("Timeline evidence is incomplete; no choice was inferred."),
            {exact: false},
          )
          ->Expect.target
          ->Expect.visible
          await Page.byText(page, Label("Input processing failed."), {exact: false})
          ->Expect.target
          ->Expect.count(0)
        },
      )
    }),
  )
})

verify(
  "suspends ambiguous timelines without stopping live input",
  withPage(async page => {
    await Page.goto(page, source ++ "?ambiguous=1")
    await diagnostics(page)
    await startSubscription(page)
    let sourceId = "ambiguous-browser"
    let row = row(rows(page), _)
    await start(page, sourceId)
    await echo(page, sourceId, 2, 0, "start-structured")
    await tick(page, sourceId, 3, 1000)
    await row("Opening attack")->Expect.target->Expect.visible
    await record(
      page,
      sourceId,
      4,
      1200,
      "[12:00:00.000] StartsCasting 14:40000001:Boss:AB:Cast:10000001:Player:1.0:0:0:0:0",
    )
    await Page.text(page, "Live input stopped.")->Expect.target->Expect.count(0)
    await tick(page, sourceId, 5, 1500)
    await exact(page, "Opening soon")->Expect.target->Expect.count(0)
    await row("Opening attack")->Expect.target->Expect.count(0)
    await pluginLog(page)
    await Page.byText(
      page,
      Label("Timeline suspended after conflicting control signals"),
      {exact: false},
    )
    ->Expect.target
    ->Expect.visible
    await Page.byText(page, Label("Input processing failed."), {exact: false})
    ->Expect.target
    ->Expect.count(0)
  }),
)

verify(
  "drives timeline output and cancellation from status-effect host messages",
  withPage(async page => {
    await Page.goto(page, source ++ "?status=1")
    await diagnostics(page)
    let sourceId = "status-browser"
    let row = row(rows(page), _)
    await start(page, sourceId)
    await record(
      page,
      sourceId,
      2,
      0,
      "26|2026-11-03T12:00:00+09:00|D71|Effect|5.00|40000001|Boss|10000001|Player|00|50000|60000|0123456789abcdef",
    )
    await row("Opening attack")->Expect.target->Expect.visible
    await tick(page, sourceId, 3, 1500)
    await exact(page, "Opening soon")->Expect.target->Expect.visible
    await record(
      page,
      sourceId,
      4,
      1600,
      "[12:00:01.600] StatusRemove 1E:D71:Effect:opaque:40000001:Boss:10000001:Player:00",
    )
    await row("Opening attack")->Expect.target->Expect.count(0)
    await exact(page, "Opening soon")->Expect.target->Expect.count(0)
    await Page.byText(page, Label("Input processing failed."), {exact: false})
    ->Expect.target
    ->Expect.count(0)
  }),
)

verify(
  "updates live content with the interface language only while following it",
  withPage(async page => {
    await Page.goto(page, source ++ "?branch=1")
    let sourceId = "language-follow"
    let inputs = [
      Host.raw({"kind": "inputStarted", "sourceId": sourceId}),
      Host.raw({
        "kind": "zoneSnapshot",
        "sourceId": sourceId,
        "sequence": 1,
        "elapsedMs": 0,
        "zoneId": "123",
      }),
      Host.raw({
        "kind": "log",
        "sourceId": sourceId,
        "sequence": 2,
        "elapsedMs": 0,
        "imported": false,
        "line": "[12:00:00.000] ChatLog 00:0038::start-structured",
      }),
    ]
    await Host.sendInputs(page, inputs)
    let timeline = Page.byRole(
      page,
      "list",
      {name: Pattern(/^(Live timeline|실시간 타임라인)$/)},
    )
    await diagnostics(page)
    await row(timeline, "Opening attack")->Expect.target->Expect.visible
    await tab(page, "App settings")
    await Settings.chooseSetting(page, "Interface language", "한국어")
    await tab(page, "진단")
    await row(timeline, "첫 공격")->Expect.target->Expect.visible
    await tab(page, "인카운터")
    await tab(page, "콘텐츠 언어")
    await Settings.chooseSetting(page, "전투 콘텐츠 언어", "English")
    await tab(page, "진단")
    await row(timeline, "Opening attack")->Expect.target->Expect.visible
  }),
)
