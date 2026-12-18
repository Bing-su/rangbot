open BrowserTest
module Host = SurfaceHostFixture

type event
type buffer
type pixels
type listener = event => unit
type storage
type diagnosticFrame = {surface: string, frameId: float, width: int, height: int}
type caseId = {testId: string}
type report = {results: array<caseId>}
type recorded = {code: string, recordedAt: string}
type reported = {results: array<recorded>}
type download
type output = {frameId: float, width: float}
type context = {logLanguage: string}
type change = {inputIndex: float, logLanguage: string}
type input = {kind: string, sequence: float, line?: string}
type exported = {
  revision: string,
  sourceId: string,
  contentLanguage: string,
  context: context,
  logLanguageChanges: array<change>,
  inputs: array<input>,
}

@val external global: 'global = "globalThis"
@val external navigator: 'global = "navigator"
@val @scope("Object") external define: ('global, string, 'property) => unit = "defineProperty"
@val @scope("Object") external assign: (event, 'data) => event = "assign"
@val @scope("Reflect") external set: ('global, string, 'data) => bool = "set"
@val @scope("JSON") external parse: string => unknown = "parse"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@val @scope("Date") external now: unit => float = "now"
@val @scope("Date") external dateMs: string => float = "parse"
@val @scope("globalThis") external copied: string = "diagnosticCopy"
@val @scope("globalThis") external inputSource: option<string> = "diagnosticInputSource"
@val @scope("globalThis") external lostSource: option<string> = "diagnosticLostSource"
@val @scope("globalThis") external overlayWidth: option<int> = "diagnosticOverlayWidth"
@val @scope("globalThis") external overlayHeight: option<int> = "diagnosticOverlayHeight"
@val @scope("document") external root: node = "documentElement"
@get external dataset: node => dict<string> = "dataset"
@val external listen: (string, listener) => unit = "addEventListener"
@val external unlisten: (string, listener) => unit = "removeEventListener"
@val external dispatch: event => bool = "dispatchEvent"
@new external event: string => event = "Event"
@new external message: (@as("message") _, {"data": unknown}) => event = "MessageEvent"
@new external buffer: int => buffer = "ArrayBuffer"
@new external readPixels: (buffer, int, int) => pixels = "Uint8Array"
@send external somePixel: (pixels, (int, int) => bool) => bool = "some"
@val @scope("Object") external hasOwn: (unknown, string) => bool = "hasOwn"
@val external string: 'value => string = "String"
@get_index external item: (array<'value>, int) => option<'value> = ""
external raw: 'value => unknown = "%identity"
external frame: unknown => diagnosticFrame = "%identity"
@val external storage: storage = "localStorage"
@send external store: (storage, string, string) => unit = "setItem"
@send external read: (storage, string) => Null.t<string> = "getItem"
@send external press: (keyboard, string) => promise<unit> = "press"
@send external filter: (locator, {"hasText": string}) => locator = "filter"
@send external withChild: (locator, {"has": locator}) => locator = "filter"
@send external last: locator => locator = "last"
@send external attribute: (locator, string) => promise<Null.t<string>> = "getAttribute"
@send external attributeMatches: (matcher, string, RegExp.t) => promise<unit> = "toHaveAttribute"
@send
external accessibleDescription: (matcher, RegExp.t) => promise<unit> = "toHaveAccessibleDescription"
@send external matchObject: (valueMatcher, 'test) => unit = "toMatchObject"
@module("@playwright/test") @scope("expect")
external partial: 'value => unknown = "objectContaining"
@module("@playwright/test") @scope("expect")
external patternValue: RegExp.t => unknown = "stringMatching"
@send external download: (page, @as("download") _) => promise<download> = "waitForEvent"
@send external saveAs: (download, string) => promise<unit> = "saveAs"
@module("node:fs/promises")
external readFile: (string, @as("utf8") _) => promise<string> = "readFile"

let setup = () => {
  let capacity = 5760000
  let diagnostic = buffer(capacity)
  let publish = (surface, buffer) =>
    dispatch(
      assign(
        event("sharedbufferreceived"),
        {
          "additionalData": {"kind": "overlayBuffer", "surface": surface, "capacity": capacity},
          "getBuffer": () => buffer,
        },
      ),
    )->ignore
  let send = data => dispatch(message({"data": data}))->ignore
  let present = descriptor => {
    let wire = parse(descriptor)
    if (
      wire !== raw(Null.null) &&
      hasOwn(wire, "surface") &&
      hasOwn(wire, "frameId") &&
      hasOwn(wire, "width") &&
      hasOwn(wire, "height")
    ) {
      let frame = frame(wire)
      if frame.surface == "diagnostic" {
        let pixels = readPixels(diagnostic, 0, frame.width * frame.height * 4)
        if pixels->somePixel((value, index) => mod(index, 4) == 3 && value != 0) {
          dataset(root)->Dict.set("diagnosticFrame", stringify(wire))
        }
      }
    }
  }
  let post = command => {
    let framePrefix = "rangbot:surface:"
    let previewPrefix = "rangbot:surface-preview:"
    if command == "rangbot:surfaces:connect" {
      ["timeline", "alerts", "diagnostic"]->Array.forEach(surface =>
        publish(surface, surface == "diagnostic" ? diagnostic : buffer(capacity))
      )
    } else if command->String.startsWith(framePrefix) {
      present(command->String.slice(~start=String.length(framePrefix)))
    } else if command->String.startsWith(previewPrefix) {
      send(
        raw({
          "kind": "surfacePreviewStatus",
          "surface": command->String.slice(~start=String.length(previewPrefix)),
          "ok": true,
        }),
      )
    } else {
      if command->String.startsWith("rangbot:position:") {
        let status = {
          "kind": "positionStatus",
          "surface": "timeline",
          "enabled": command->String.endsWith(":on"),
        }
        send(
          command->String.endsWith(":off")
            ? raw({
                "kind": "positionStatus",
                "surface": "timeline",
                "enabled": false,
                "position": {"left": 20, "top": 30},
              })
            : raw(status),
        )
      }
      if command->String.startsWith("rangbot:diagnostics:") {
        let requestId = item(command->String.split(":"), 2)
        send(
          raw({
            "actVersion": "3.8",
            "captureStarted": false,
            "captureStopped": false,
            "captureSaved": false,
            "captureStatus": "Idle",
            "gameSourceLost": switch lostSource {
            | Some(value) => Null.make(value)
            | None => Null.null
            },
            "packetProfileIssue": Null.null,
            "packetAttachAttempts": 1,
            "packetAttachFailures": 0,
            "packetAttachLogId": Null.null,
            "packetHeaderChecks": 0,
            "territoryResets": 0,
            "unsupportedFamilies": [],
            "packetInvalidFrames": 0,
            "gameBuild": Null.null,
            "inputSource": switch inputSource {
            | Some(value) => Null.make(value)
            | None => Null.null
            },
            "kind": "hostDiagnostics",
            "overlayWidth": switch overlayWidth {
            | Some(value) => Null.make(value)
            | None => Null.null
            },
            "overlayHeight": switch overlayHeight {
            | Some(value) => Null.make(value)
            | None => Null.null
            },
            "overlayPositionVisible": Null.null,
            "overlayFrameSequence": Null.null,
            "overlayReady": overlayHeight !== None,
            "packetCallbacks": 1,
            "packetFamilies": [
              {
                "actualPayloadBytes": 18,
                "decodeRejected": 0,
                "decodeLogId": 7,
                "minimumPayloadBytes": 19,
                "group": "MapEffect",
                "family": "MapEffect4",
                "firstSequence": Null.null,
                "lastMismatchBytes": 18,
                "lastSequence": Null.null,
                "lengthMismatches": 1,
                "noOutput": 0,
                "opcode": 912,
                "produced": 0,
                "queueRejected": 0,
                "queued": 0,
                "received": 1,
              },
            ],
            "packetProfile": "WaitingForBuild",
            "packetSubscribed": true,
            "pluginVersion": "1.0",
            "processSubscribed": true,
            "region": Null.null,
            "replayEvidence": Null.null,
            "replayStatus": "Idle",
            "requestId": requestId,
          }),
        )
      }
    }
  }
  define(
    global,
    "chrome",
    {
      "configurable": true,
      "value": {
        "webview": {
          "addEventListener": (kind, listener) => listen(kind, listener),
          "removeEventListener": (kind, listener) => unlisten(kind, listener),
          "postMessage": post,
        },
      },
    },
  )
  define(
    navigator,
    "clipboard",
    {
      "configurable": true,
      "value": {
        "writeText": text => set(global, "diagnosticCopy", text)->ignore,
      },
    },
  )
}

let textCopy = () => string(copied)
let copy = page => Page.evaluate(page, textCopy)
let save = value => store(storage, "rangbot.settings", value)
let saved = () => read(storage, "rangbot.settings")
let time = () => now()
let tab = (page, label) => Page.exactRole(page, "tab", label)->Locator.click
let diagnostics = page => tab(page, "Diagnostics")
let button = (page, label) => Page.role(page, "button", label)
let click = (page, label) => button(page, label)->Locator.click
let text = (page, label) => Page.text(page, label)->Expect.target->Expect.visible
let exactly = (page, label) =>
  Page.byText(page, Label(label), {exact: true})->Expect.target->Expect.visible
let pattern = (page, regex) => Page.byText(page, Pattern(regex), {})->Expect.target->Expect.visible
let key = (page, name) => press(Page.keyboard(page), name)
let send = (page, value) => Host.sendInput(page, raw(value))
let reopen = async page => {
  let _ = await Page.reload(page)
}
let pluginLog = page => Page.role(page, "tab", "Plugin Log")->Locator.click
let fullTest = page => Page.role(page, "region", "Full Test")
let log = page => Page.role(page, "list", "Recent diagnostics")
let diagnostic = (rows, label) => Locator.byRole(rows, "listitem", {})->filter({"hasText": label})
let card = (page, rows, label) =>
  Locator.byRole(rows, "listitem", {})->withChild({"has": button(page, label)})
let details = rows => rows->Locator.byText(Label("Details"), {exact: true})->Locator.click
let openReplay = async (page, name, tools) => {
  let replay = Page.exactRole(page, "tab", name)
  if !(await Locator.visible(replay)) {
    await tab(page, tools)
  }
  await Locator.click(replay)
}
let replay = page => openReplay(page, "Replay recording", "Developer tools")
let koSettings = `version = 12
uiLanguage = "ko"
contentLanguage = "en"
logLanguage = "followPlugin"
speechEnabled = true
soundEnabled = true
overlayAlerts = true
overlayTimeline = true
overlayScale = 100
overlayStyle = "light"
timelineDensity = "comfortable"
[triggerOptions]`

beforeEach(withPage(page => Page.init(page, setup)))

verify(
  "records combat decisions only on request and resets recording after reload",
  withPage(async page => {
    await Clock.freeze(page, "2026-11-07T12:00:00Z", "2026-11-07T13:00:00Z")
    await Page.goto(page, "/")
    let sourceId = "decision-test"
    let cast = sequence =>
      send(
        page,
        {
          "kind": "log",
          "sourceId": sourceId,
          "sequence": sequence,
          "elapsedMs": sequence * 100,
          "imported": false,
          "line": "[12:00:00.000] StartsCasting 14:40000001:Honey B. Lovely:9164:Call Me Honey:E0000000::5.00:100:100:0:0",
        },
      )
    await send(page, {"kind": "inputStarted", "sourceId": sourceId})
    await send(
      page,
      {
        "kind": "zoneSnapshot",
        "sourceId": sourceId,
        "sequence": 1,
        "elapsedMs": 0,
        "zoneId": "4CB",
      },
    )
    await cast(2)
    await diagnostics(page)
    await tab(page, "Plugin Log")
    let recording = Page.role(page, "switch", "Record combat decisions")
    let decisions = log(page)->Locator.byText(Pattern(/Combat decision recorded/), {})
    await recording->Expect.target->Expect.not->Expect.checked
    await decisions->Expect.target->Expect.count(0)
    await step("record only while enabled and retain stopped records", async () => {
      await Locator.focus(recording)
      await key(page, "Space")
      await recording->Expect.target->Expect.checked
      await cast(3)
      await decisions->Expect.target->Expect.count(1)
      await Locator.click(recording)
      await cast(4)
      await decisions->Expect.target->Expect.count(1)
      await click(page, "Copy filtered logs")
      let copied = await copy(page)
      copied->Expect.value->Expect.contains("\"messageKey\": \"global.aoe\"")
      copied->Expect.value->Expect.valueNot->Expect.contains("Honey B. Lovely")
    })
    await step("do not persist recording across restarts", async () => {
      await Locator.click(recording)
      await reopen(page)
      await diagnostics(page)
      await tab(page, "Plugin Log")
      await recording->Expect.target->Expect.not->Expect.checked
    })
  }),
)

verify(
  "shows the recording control and explanation in Korean at narrow width",
  withPage(async page => {
    await Page.initWith(page, save, koSettings)
    await Page.resize(page, {width: 640, height: 720})
    await Page.goto(page, "/")
    await tab(page, "진단")
    await tab(page, "플러그인 로그")
    let recording = Page.role(page, "switch", "전투 판단 기록")
    await recording->Expect.target->Expect.not->Expect.checked
    await recording->Expect.target->accessibleDescription(/최근 판단 100개/)
    await Locator.click(recording)
    await recording->Expect.target->Expect.checked
  }),
)

verify(
  "does not invent an unresolved layout for the MapEffectSingle capture group",
  withPage(async page => {
    await Page.goto(page, "/")
    await diagnostics(page)
    await click(page, "Run all")
    await click(page, "Copy result")
    let ids: ZodSchema.t<report> = ZodSchema.object({
      "results": ZodSchema.array(ZodSchema.object({"testId": ZodSchema.text()})),
    })
    let run = ZodSchema.parse(ids, (await copy(page))->parse)
    run.results
    ->Array.map(result => result.testId)
    ->Expect.value
    ->Expect.valueNot
    ->Expect.contains("packets.decode.MapEffectSingle")
  }),
)

verify(
  "sorts log sources by time and distinguishes filtered empty results",
  withPage(async page => {
    await Page.goto(page, "/")
    let entries = [
      {"id": 1, "time": 1.0, "level": "info", "source": "connection", "code": "OLD_HOST"},
      {
        "id": 2,
        "time": 8_000_000_000_000.0,
        "level": "info",
        "source": "connection",
        "code": "PACKET_ATTACH_FAILED",
      },
    ]
    let update = entries => send(page, {"kind": "pluginLog", "entries": entries})
    await update(entries)
    await diagnostics(page)
    await click(page, "Run all")
    await step("jump to the first failed check", async () => {
      await Page.byRole(page, "button", {name: Pattern(/Failed: [1-9]/)})->Locator.click
      await Page.locate(page, "#check-packets")->Expect.target->Expect.focused
    })
    await pluginLog(page)
    let log = log(page)
    let list = Locator.byRole(log, "listitem", {})
    await list->Locator.first->Expect.target->Expect.containsText("Packet connection failed")
    await list->last->Expect.target->Expect.containsText("OLD_HOST")
    await log
    ->Locator.byRole("button", {name: Pattern(/Packet decoding · MapEffect4/)})
    ->Expect.target
    ->Expect.visible
    let connection = Locator.byRole(
      log,
      "button",
      {name: Pattern(/Test · Passed · ACT connection/)},
    )
    await Locator.click(connection)
    await connection->Expect.target->Expect.attribute("aria-expanded", "true")
    await log
    ->Locator.byText(Pattern(/connection\.webview/), {})
    ->last
    ->Expect.target
    ->Expect.visible
    await update(
      entries->Array.concat([
        {
          "id": 3,
          "time": 8_100_000_000_000.0,
          "level": "info",
          "source": "connection",
          "code": "LATEST_HOST",
        },
      ]),
    )
    await list->Locator.first->Expect.target->Expect.containsText("LATEST_HOST")
    await connection->Expect.target->Expect.attribute("aria-expanded", "true")
    await step("clear an empty filter", async () => {
      await Page.role(page, "combobox", "Source")->Locator.click
      await Page.role(page, "option", "Engine")->Locator.click
      await Page.role(page, "combobox", "Level")->Locator.click
      await Page.exactRole(page, "option", "Error")->Locator.click
      await text(page, "No matching events.")
      await click(page, "Clear filters")
      await log->Locator.text("Packet connection failed")->Expect.target->Expect.visible
    })
  }),
)

type stringConstructor
@val external stringConstructor: stringConstructor = "String"
@module("@playwright/test") @scope("expect") external any: stringConstructor => unknown = "any"
@send external defined: valueMatcher => unit = "toBeDefined"

let copyResult = rows => Locator.role(rows, "button", "Copy result")
let point = (width, height) => {"width": width, "height": height}

let observeSources = (page, active, lost, messages) =>
  Page.evaluateWith(
    page,
    ((active, lost, messages)) => {
      set(global, "diagnosticInputSource", active)->ignore
      set(global, "diagnosticLostSource", lost)->ignore
      messages->Array.forEach(data => dispatch(message({"data": data}))->ignore)
    },
    (active, lost, messages),
  )

let logSignal = (sourceId, sequence, elapsedMs, rawLine) =>
  raw({
    "elapsedMs": elapsedMs,
    "kind": "overlayEvent",
    "imported": false,
    "sequence": sequence,
    "sourceId": sourceId,
    "payload": stringify({
      "type": "LogLine",
      "line": rawLine->String.split("|"),
      "rawLine": rawLine,
    }),
  })

verify(
  "runs isolated checks, preserves settings, and opens a failed check's log",
  withPage(async page => {
    let original = await step("Configures the window and opens Diagnostics", async () => {
      await Page.goto(page, "/")
      let width = Page.role(page, "spinbutton", "Window width")
      await width->Locator.fill("640")
      await width->Locator.press("Tab")
      await diagnostics(page)
      await Page.role(page, "tablist", "Diagnostics")
      ->Expect.target
      ->Expect.css("flex-direction", Label("row"))
      await Page.evaluate(page, saved)
    })
    await click(page, "Run all")
    let rows = fullTest(page)
    let result = copyResult(rows)
    await result->Expect.target->Expect.enabled
    await Locator.click(result)
    let report = (await copy(page))->parse
    report
    ->Expect.value
    ->matchObject({
      "environment": {"actVersion": "3.8"},
      "results": Expect.containing([
        partial({
          "mode": "live",
          "status": "passed",
          "testId": "connection.webview",
          "recordedAt": any(stringConstructor),
        }),
        partial({"mode": "sample", "status": "passed", "testId": "overlay.timeline"}),
        partial({"mode": "sample", "status": "passed", "testId": "overlay.canvas"}),
        partial({"mode": "live", "status": "failed", "testId": "overlay.window"}),
        partial({"mode": "sample", "status": "passed", "testId": "settings.round-trip"}),
        partial({
          "code": "PACKET_LENGTH_MISMATCH",
          "logIds": Expect.containing(["host:7"]),
          "status": "failed",
          "testId": "packets.decode.MapEffect4",
        }),
      ]),
      "schemaVersion": 1,
    })
    (await Page.evaluate(page, saved))->Expect.value->Expect.same(original)
    let overlay = card(page, rows, "Rerun · Overlay")
    await step("Acknowledges a diagnostic frame at the configured width", async () => {
      await details(overlay)
      await overlay->Locator.role("button", "Preview")->Locator.click
      let html = Page.locate(page, "html")
      await html
      ->Expect.target
      ->attributeMatches("data-diagnostic-frame", /"surface":"diagnostic"/u)
      let schema: ZodSchema.t<output> = ZodSchema.object({
        "frameId": ZodSchema.finiteNumber()->ZodSchema.integral,
        "width": ZodSchema.finiteNumber(),
      })
      let captured = (await attribute(html, "data-diagnostic-frame"))->Null.getOr("")->parse
      let frame = schema->ZodSchema.parse(captured)
      await Locator.click(result)
      (await copy(page))->Expect.value->Expect.valueNot->Expect.contains("NATIVE_PREVIEW_SHOWN")
      frame.width->Expect.value->Expect.same(640.0)
      await send(
        page,
        {
          "kind": "surfacePresented",
          "surface": "diagnostic",
          "frameId": frame.frameId,
          "ok": true,
          "diagnostic": "displayed",
        },
      )
      await Expect.poll(
        async () => {
          await Locator.click(result)
          await copy(page)
        },
      )->Expect.pollContains("NATIVE_PREVIEW_SHOWN")
    })
    await step("Confirms the preview and opens a correlated log", async () => {
      let beforeConfirmation = await Page.evaluate(page, time)
      await overlay->Locator.role("button", "Confirm")->Locator.click
      let confirmed = overlay->Locator.locate("li")->filter({"hasText": "USER_CONFIRMED"})
      await confirmed->Locator.byText(Label("Technical details"), {exact: true})->Locator.click
      await overlay
      ->Locator.byText(Label("USER_CONFIRMED"), {exact: true})
      ->Expect.target
      ->Expect.visible
      await Locator.click(result)
      let schema: ZodSchema.t<reported> = ZodSchema.object({
        "results": ZodSchema.array(
          ZodSchema.object({"code": ZodSchema.text(), "recordedAt": ZodSchema.text()}),
        ),
      })
      let updated = schema->ZodSchema.parse((await copy(page))->parse)
      let confirmation = updated.results->Array.find(value => value.code == "USER_CONFIRMED")
      confirmation->Expect.value->defined
      confirmation
      ->Option.mapOr("", value => value.recordedAt)
      ->dateMs
      ->Expect.value
      ->Expect.atLeast(beforeConfirmation)
      await diagnostic(overlay, "overlay.window")
      ->Locator.role("button", "Plugin Log")
      ->Locator.click
      await Page.role(page, "tab", "Plugin Log")
      ->Expect.target
      ->Expect.attribute("aria-selected", "true")
      let panel = Page.role(page, "tabpanel", "Plugin Log")
      await panel
      ->Locator.byRole("button", {name: Pattern(/Test · Failed · Overlay window/)})
      ->Locator.click
      await panel->Locator.byText(Pattern(/NATIVE_WINDOW/), {})->last->Expect.target->Expect.visible
    })
    await step("copies only the correlated test result", async () => {
      await click(page, "Copy filtered logs")
      let report = await copy(page)
      report->Expect.value->Expect.contains("overlay.window")
      report->Expect.value->Expect.valueNot->Expect.contains("overlay.timeline")
    })
    await Page.role(page, "tab", "Full Test")->Locator.click
    await rows->Locator.role("button", "Rerun · Settings")->Locator.click
    await result->Expect.target->Expect.enabled
    await overlay->Locator.byText(Label("Details"), {exact: true})->Expect.target->Expect.visible
    let lifecycle = card(page, rows, "Rerun · Lifecycle")
    let rerun = button(page, "Rerun · Lifecycle")
    await step("A transport gap is not a game reconnect", async () => {
      let sourceId = "act-a"
      await observeSources(
        page,
        sourceId,
        sourceId,
        [
          raw({"kind": "inputStarted", "sourceId": sourceId}),
          raw({"elapsedMs": 0, "kind": "tick", "sequence": 1, "sourceId": sourceId}),
          raw({"elapsedMs": 1, "kind": "tick", "sequence": 3, "sourceId": sourceId}),
          raw({
            "elapsedMs": 2,
            "kind": "overlayEvent",
            "imported": false,
            "sequence": 4,
            "sourceId": sourceId,
            "payload": `{"type":"ChangeZone","zoneID":134,"zoneName":null}`,
          }),
        ],
      )
      await rows->Locator.role("button", "Rerun · Lifecycle")->Locator.click
      await details(lifecycle)
      await diagnostic(lifecycle, "lifecycle.reconnect")
      ->Expect.target
      ->Expect.containsText("Check manually")
    })
    await step("Exports correlated game loss and recovery evidence", async () => {
      await observeSources(
        page,
        "act-b",
        "act-a",
        [
          raw({"elapsedMs": 3, "kind": "sourceLost", "sequence": 5, "sourceId": "act-a"}),
          raw({"kind": "inputStarted", "sourceId": "act-b"}),
          logSignal("act-b", 1, 1, "32|2026-11-03T12:00:00+09:00|0"),
        ],
      )
      await Locator.click(rerun)
      await diagnostic(lifecycle, "lifecycle.disconnect")
      ->Expect.target
      ->Expect.containsText("Passed")
      await diagnostic(lifecycle, "lifecycle.reconnect")
      ->Expect.target
      ->Expect.containsText("Check manually")
      await Host.sendInput(
        page,
        logSignal("act-b", 2, 2, "01|2026-11-03T12:00:00+09:00|86|Middle La Noscea|0"),
      )
      await Locator.click(rerun)
      await diagnostic(lifecycle, "lifecycle.reconnect")
      ->Expect.target
      ->Expect.containsText("Passed")
      await Locator.click(result)
      let report = await copy(page)
      report
      ->parse
      ->Expect.value
      ->matchObject({
        "results": Expect.containing([
          partial({
            "actual": {
              "browserClearedOnLoss": true,
              "hostObservedGameLoss": true,
              "lossSourceMatches": true,
            },
            "status": "passed",
            "testId": "lifecycle.disconnect",
          }),
          partial({
            "actual": {
              "receivedFromNewSource": true,
              "activeSourceMatches": true,
              "latestGameInputSequence": 2,
            },
            "status": "passed",
            "testId": "lifecycle.reconnect",
          }),
        ]),
      })
      report->Expect.value->Expect.valueNot->Expect.contains("act-a")
      report->Expect.value->Expect.valueNot->Expect.contains("act-b")
    })
  }),
)

[(100, 520, "passed"), (150, 520, "passed"), (150, 500, "failed")]->Array.forEach(((
  scale,
  height,
  status,
)) => {
  let scaleLabel = Int.toString(scale)
  let heightLabel = Int.toString(height)
  verify(
    `compares configured physical bounds at scale ${scaleLabel} with native height ${heightLabel}`,
    withPage(async page => {
      let preferences = `version = 12
uiLanguage = "en"
contentLanguage = "en"
logLanguage = "en"
speechEnabled = false
soundEnabled = false
overlayTimeline = true
overlayAlerts = true
overlayScale = ${scaleLabel}
overlayStyle = "dark"
timelineDensity = "compact"
[triggerOptions]
[surfaceSizes.timeline]
width = 640
height = 520
[surfaceSizes.alerts]
width = 560
height = 440`
      await Page.initWith(
        page,
        ((height, preferences)) => {
          set(global, "diagnosticOverlayWidth", 640)->ignore
          set(global, "diagnosticOverlayHeight", height)->ignore
          store(storage, "rangbot.settings", preferences)
        },
        (height, preferences),
      )
      await Page.goto(page, "/")
      await diagnostics(page)
      await click(page, "Run all")
      let result = copyResult(fullTest(page))
      await result->Expect.target->Expect.enabled
      await Locator.click(result)
      (await copy(page))
      ->parse
      ->Expect.value
      ->matchObject({
        "results": Expect.containing([
          partial({
            "testId": "overlay.scale",
            "status": status,
            "expected": point(640, 520),
            "actual": point(640, height),
          }),
          partial({
            "testId": "overlay.canvas",
            "status": "passed",
            "expected": point(640, 520),
            "actual": point(640, 520),
          }),
        ]),
      })
    }),
  )
})

verify(
  "keeps preview available and cancels positioning when leaving settings",
  withPage(async page => {
    await Page.goto(page, "/")
    await send(page, {"kind": "spikeCounts", "live": 0, "imported": 0})
    let preview = Page.exactRole(page, "button", "Show in game")
    let move = button(page, "Move / resize overlay")
    let finish = button(page, "Finish positioning")
    await exactly(page, "Connecting to input")
    await Locator.click(preview)
    await button(page, "I see the overlay")->Expect.target->Expect.count(0)
    await Locator.click(move)
    await finish->Expect.target->Expect.visible
    await tab(page, "App settings")
    await tab(page, "Encounter")
    await move->Expect.target->Expect.enabled
    (await Page.evaluate(page, saved))->Expect.value->Expect.same(Null.null)
    await Locator.click(move)
    await Locator.click(finish)
    await preview->Expect.target->Expect.enabled
    await Locator.click(preview)
    await Page.exactRole(page, "tab", "Overlay")
    ->Expect.target
    ->Expect.attribute("aria-selected", "true")
  }),
)

let recordingSchema: ZodSchema.t<exported> = ZodSchema.object({
  "revision": ZodSchema.text(),
  "sourceId": ZodSchema.text(),
  "contentLanguage": ZodSchema.text(),
  "context": ZodSchema.object({"logLanguage": ZodSchema.text()}),
  "logLanguageChanges": ZodSchema.array(
    ZodSchema.object({
      "inputIndex": ZodSchema.finiteNumber(),
      "logLanguage": ZodSchema.text(),
    }),
  ),
  "inputs": ZodSchema.array(
    ZodSchema.object({
      "kind": ZodSchema.text(),
      "sequence": ZodSchema.finiteNumber(),
      "line": ZodSchema.optional(ZodSchema.text()),
    }),
  ),
})

verify(
  "exports raw replay inputs only on request and discards retained evidence",
  withPageAndInfo(async (page, info) => {
    await Page.goto(page, "/")
    await diagnostics(page)
    await replay(page)
    let save = button(page, "Save raw recording")
    await save->Expect.target->Expect.disabled
    await save->Expect.target->accessibleDescription(/not anonymized/)
    await click(page, "Record next connection")
    await step("set the language before recording starts while diagnostics is closed", async () => {
      await tab(page, "Encounter")
      await tab(page, "Content language")
      await Page.exactRole(page, "combobox", "Encounter language")->Locator.click
      await Page.exactRole(page, "option", "한국어")->Locator.click
    })
    await Host.sendInputs(
      page,
      [
        raw({"kind": "inputStarted", "sourceId": "replay-browser"}),
        raw({"kind": "tick", "sourceId": "replay-browser", "sequence": 1, "elapsedMs": 0}),
        raw({
          "kind": "spikeCounts",
          "live": 1,
          "imported": 0,
          "gameLogLanguage": {"sourceId": "replay-browser", "locale": "ja"},
        }),
        raw({
          "kind": "log",
          "sourceId": "replay-browser",
          "sequence": 2,
          "elapsedMs": 10,
          "imported": false,
          "line": "[12:00:00.000] StartsCasting 14:40000001:새 보스:9164:새 번역:10000001:Private Player:5.00:100:100:0:0",
        }),
      ],
    )
    await diagnostics(page)
    await text(page, "Recording inputs.")
    await pattern(page, /[0-9,]+ B$/)
    await step("download contains the observed source and input", async () => {
      let pending = download(page)
      await Locator.click(save)
      let downloaded = await pending
      let file = outputPath(info, "replay.json")
      await saveAs(downloaded, file)
      let recording = recordingSchema->ZodSchema.parse((await readFile(file))->parse)
      recording
      ->Expect.value
      ->Expect.equalValue({
        "revision": patternValue(/^source-sha256:[0-9a-f]{64}$/),
        "sourceId": "replay-browser",
        "contentLanguage": "ko",
        "context": {"logLanguage": "unknown"},
        "logLanguageChanges": [{"inputIndex": 1, "logLanguage": "ja"}],
        "inputs": [
          raw({"kind": "tick", "sequence": 1}),
          raw({
            "kind": "log",
            "sequence": 2,
            "line": "[12:00:00.000] StartsCasting 14:40000001:새 보스:9164:새 번역:10000001:Private Player:5.00:100:100:0:0",
          }),
        ],
      })
    })
    await step("stop retains evidence, discard and reload clear it", async () => {
      await click(page, "Stop / cancel waiting")
      await save->Expect.target->Expect.enabled
      await click(page, "Discard recording")
      await save->Expect.target->Expect.disabled
      await click(page, "Record next connection")
      await reopen(page)
      await diagnostics(page)
      await replay(page)
      await exactly(page, "Recording is off.")
    })
  }),
)

verify(
  "explains raw replay privacy and waiting in Korean at narrow width",
  withPage(async page => {
    await Page.initWith(page, save, koSettings)
    await Page.resize(page, {width: 640, height: 720})
    await Page.goto(page, "/")
    await tab(page, "진단")
    await openReplay(page, "리플레이 녹화", "개발자 도구")
    let arm = button(page, "다음 연결 녹화")
    await Locator.focus(arm)
    await key(page, "Space")
    await arm->Expect.target->Expect.disabled
    await pattern(page, /입력을 다시 연결하면 녹화가 시작됩니다/)
    await button(page, "원본 녹화 저장")
    ->Expect.target
    ->accessibleDescription(/익명화되지 않은/)
  }),
)

// Hold the conversion response until the panel cancels its worker.
let stalledWorker: unit => unit = %raw(`() => {
  const NativeWorker = globalThis.Worker;
  globalThis.Worker = class extends NativeWorker {
    constructor(url, options) {
      super(url, options);
      super.terminate();
    }
    terminate() {
      super.terminate();
      document.documentElement.dataset.exportTerminated = "true";
    }
  };
}`)

verify(
  "closing the recording panel cancels raw export",
  withPage(async page => {
    await Page.init(page, stalledWorker)
    await Page.goto(page, "/")
    await diagnostics(page)
    await replay(page)
    await click(page, "Record next connection")
    await Host.sendInputs(
      page,
      [
        raw({"kind": "inputStarted", "sourceId": "pending-export"}),
        raw({"kind": "tick", "sourceId": "pending-export", "sequence": 1, "elapsedMs": 0}),
      ],
    )
    await Page.exactRole(page, "button", "Save raw recording")->Locator.click
    await exactly(page, "Preparing download…")
    await tab(page, "Full Test")
    await Page.locate(page, "html")
    ->Expect.target
    ->Expect.attribute("data-export-terminated", "true")
  }),
)
