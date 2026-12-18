open BrowserTest
module Host = SurfaceHostFixture
module Revision = BuildRevision

type file = {name: string, mimeType: string, buffer: Revision.buffer}
type route
type response
type payload = {response: response, body: string}
type recording = {
  formatVersion: int,
  revision: string,
  encounterIds: array<string>,
  sourceId: string,
  context: ReplayRecording.context,
  contentLanguage: string,
  inputs: array<unknown>,
}
@module("node:fs/promises")
external readText: (string, @as("utf8") _) => promise<string> = "readFile"
@module("node:buffer") @scope("Buffer") external bytes: string => Revision.buffer = "from"
@module("node:buffer") @scope("Buffer") external allocate: int => Revision.buffer = "alloc"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@val @scope("process") external cwd: unit => string = "cwd"
@val @scope("globalThis") external labels: array<CanvasObservations.label> = "rangbotCanvasText"
@set external setLength: (array<CanvasObservations.label>, int) => unit = "length"
@send external upload: (locator, file) => promise<unit> = "setInputFiles"
@send external filter: (locator, {"hasText": string}) => locator = "filter"
@send external nth: (locator, int) => locator = "nth"
@send external intercept: (page, string, route => promise<unit>) => promise<unit> = "route"
@send external fetch: route => promise<response> = "fetch"
@send external body: response => promise<string> = "text"
@send external fulfill: (route, payload) => promise<unit> = "fulfill"
@send external runFor: (Clock.clock, int) => promise<unit> = "runFor"
@val @scope("Object") external replace: (dict<unit>, unknown, 'value) => unknown = "assign"

let zone = (sourceId, zoneId) =>
  Host.raw({
    "kind": "zoneSnapshot",
    "sourceId": sourceId,
    "sequence": 1,
    "elapsedMs": 0,
    "zoneId": zoneId,
  })
let log = (sourceId, sequence, elapsedMs, line) =>
  Host.raw({
    "kind": "log",
    "sourceId": sourceId,
    "sequence": sequence,
    "elapsedMs": elapsedMs,
    "imported": false,
    "line": line,
  })
let echo = (sourceId, sequence, elapsedMs, command) =>
  log(sourceId, sequence, elapsedMs, "[12:00:00.000] ChatLog 00:0038::" ++ command)
let tick = (sourceId, sequence, elapsedMs) =>
  Host.raw({"kind": "tick", "sourceId": sourceId, "sequence": sequence, "elapsedMs": elapsedMs})
let disconnected = sourceId =>
  Host.raw({"kind": "sourceLost", "sourceId": sourceId, "sequence": 3, "elapsedMs": 400})
let honey = "[12:00:00.000] StartsCasting 14:40000001:Honey B. Lovely:9164:Call Me Honey:E0000000::5.00:100:100:0:0"
let recording = (~language="en", ()) => {
  let sourceId = "inspection-test"

  (
    {
      formatVersion: 1,
      revision: Revision.sourceRevision(cwd()),
      encounterIds: ["dt-raid-r2n"],
      sourceId,
      context: {logLanguage: "en", options: Dict.make()},
      contentLanguage: language,
      inputs: [zone(sourceId, "4CB"), log(sourceId, 2, 200, honey)],
    }: recording
  )
}
let input = page => Page.label(page, "Recording JSON")
let choose = (page, value) =>
  input(page)->upload({
    name: "recording.json",
    mimeType: "application/json",
    buffer: bytes(stringify(value)),
  })
let tab = (page, name) => Page.exactRole(page, "tab", name)
let exactButton = (page, name) => Page.exactRole(page, "button", name)
let button = (page, name) => Page.role(page, "button", name)
let text = (page, label) => Page.text(page, label)->Expect.target->Expect.visible
let exact = (page, label) =>
  Page.byText(page, Label(label), {exact: true})->Expect.target->Expect.visible
let pattern = (page, re) => Page.byText(page, Pattern(re), {})->Expect.target->Expect.visible
let finished = page => pattern(page, /Replay finished/)
let incomplete = page => pattern(page, /Could not replay this recording.*incomplete/)
let row = page => Page.byRole(page, "row", {})
let openReplay = async (page, location) => {
  await Page.goto(page, location)
  await tab(page, "Diagnostics")->Locator.click
  if !(await tab(page, "Replay recording")->Locator.visible) {
    await tab(page, "Developer tools")->Locator.click
  }
  await tab(page, "Replay recording")->Locator.click
}
let firstIssue = (page, title) =>
  step("Go to first issue", async () => {
    await button(page, "Go to first issue")->Locator.click
    await Page.role(page, "heading", title)->Expect.target->Expect.focused
  })

beforeEach(withPage(page => openReplay(page, "/")))

[("en", "AoE"), ("ko", "전체 공격")]->Array.forEach(((language, label)) => {
  verify(
    `replays ${language} content independently of UI language`,
    withPage(async page => {
      await choose(page, recording(~language, ()))
      await finished(page)
      await text(
        page,
        "Inputs processed: 2 · Guidance changes: 1 · Content failures: 0 · Input gaps: 0",
      )
      let result = row(page)->filter({"hasText": "0.200"})
      await result->Locator.exactRole("cell", label)->Expect.target->Expect.count(1)
      await result->Locator.exactRole("button", label)->Locator.click
      await exact(page, "Speech text · " ++ label)
    }),
  )
})

let hasLabel = prefix => labels->Array.some(((label, _, _)) => label->String.startsWith(prefix))
let clearLabels = () => setLength(labels, 0)

verify(
  "plays and seeks the recorded timeline without losing the selected branch or repeat",
  withPage(async page => {
    await Clock.install(page)
    await Page.evaluate(page, CanvasObservations.install)
    let sourceId = "recorded-summerford"
    let value = recording()
    await choose(
      page,
      {
        ...value,
        sourceId,
        encounterIds: ["summerford"],
        inputs: [
          zone(sourceId, "86"),
          echo(sourceId, 2, 0, "rangbot start"),
          echo(sourceId, 3, 4500, "rangbot left"),
          echo(sourceId, 4, 7000, "rangbot merge"),
          echo(sourceId, 5, 10000, "rangbot cycle"),
          tick(sourceId, 6, 12300),
        ],
      },
    )
    let playback = Page.role(page, "region", "Timeline playback")
    await playback->Locator.role("button", "Play timeline")->Locator.click
    await runFor(Clock.clock(page), 4600)
    await playback->Locator.role("button", "Pause timeline")->Locator.click
    let saw = prefix =>
      Expect.poll(() => Page.evaluateWith(page, hasLabel, prefix))->Expect.pollSame(true)
    await saw("Left route confirmed")
    let position = playback->Locator.role("slider", "Timeline position")
    await position->Locator.press("End")
    await saw("Repeat 2 / 3")
    await position->Expect.target->Expect.attribute("aria-valuenow", "12300")
    await Page.evaluate(page, clearLabels)
    await position->Locator.press("Home")
    await saw("Summerford Farms training")
    Expect.equal(await Page.evaluateWith(page, hasLabel, "Repeat 2 / 3"), false)
  }),
)

verify(
  "compares different builds and rejects malformed files, replacing old results",
  withPage(async page => {
    let value = recording()
    await choose(page, value)
    await finished(page)
    await choose(page, {...value, revision: "other-build"})
    let build = button(page, "Recorded on a different build")
    await build->Expect.target->Expect.attribute("aria-expanded", "false")
    await build->Locator.press("Enter")
    await build->Expect.target->Expect.attribute("aria-expanded", "true")
    await Page.byRole(page, "note", {})
    ->Locator.byText(Pattern(/Recorded: other-build/), {})
    ->Expect.target
    ->Expect.visible

    let details = button(page, "Recording details")
    await details->Expect.target->Expect.attribute("aria-expanded", "false")
    await details->Locator.press("Space")
    await details->Expect.target->Expect.attribute("aria-expanded", "true")
    await finished(page)
    await row(page)->filter({"hasText": "0.200"})->Expect.target->Expect.containsText("AoE")
    await choose(page, {"bad": true})
    await pattern(page, /Could not replay this recording/)
    await Page.byRole(page, "table", {})->Expect.target->Expect.count(0)
    await Page.byRole(page, "note", {})->Expect.target->Expect.count(0)
  }),
)

verify(
  "reports the input that suspended a timeline and counts the suspension once",
  withPage(async page => {
    let encounterId = "replay-ambiguous"
    let sourceId = "replay-fault"
    let timeline = await readText("tests/fixtures/ambiguous-timeline.kdl")
    let entry = {
      "id": encounterId,
      "zoneIds": ["123"],
      "encounter": {"zoneId": "123", "timeline": timeline},
      "catalogs": ContentCatalog.readCatalogs({en: "", ko: ""}),
    }
    await intercept(page, "**/src/content/EncounterRegistry.res.js*", async route => {
      let response = await fetch(route)
      let script = await body(response)
      // The ambiguous timeline is the same fixture used by live input.
      await fulfill(
        route,
        {response, body: script ++ "\nregistry.push(" ++ stringify(entry) ++ ");"},
      )
    })
    await openReplay(page, BrowserServers.sourceUrl ++ "/")
    let value = recording()
    await choose(
      page,
      {
        ...value,
        sourceId,
        encounterIds: [encounterId],
        inputs: [
          zone(sourceId, "123"),
          echo(sourceId, 2, 100, "start-structured"),
          log(
            sourceId,
            3,
            1100,
            "[12:00:00.000] StartsCasting 14:40000001:Boss:AB:Cast:10000001:Player:1.0:0:0:0:0",
          ),
          tick(sourceId, 4, 1200),
          tick(sourceId, 5, 1300),
        ],
      },
    )
    await finished(page)
    await pattern(page, /Timeline suspensions: 1$/)
    await firstIssue(page, "First issue · 1.100 s")
    await pattern(page, /Timeline suspended after conflicting control signals · replay-ambiguous/)
  }),
)

verify(
  "reports input gaps instead of presenting a complete observation stream",
  withPage(async page => {
    let value = recording()
    let inputs =
      value.inputs->Array.mapWithIndex((input, index) =>
        index == 1 ? replace(Dict.make(), input, {"sequence": 3}) : input
      )
    await choose(page, {...value, inputs})
    await finished(page)
    await text(
      page,
      "Inputs processed: 2 · Guidance changes: 0 · Content failures: 0 · Input gaps: 1",
    )
    await firstIssue(page, "First issue · 0.200 s")
    await text(page, "Input gap detected at sequence 3.")
  }),
)

verify(
  "identifies a recorded input disconnection separately from a sequence gap",
  withPage(async page => {
    let value = recording()
    await choose(
      page,
      {...value, inputs: value.inputs->Array.concat([disconnected(value.sourceId)])},
    )
    await finished(page)
    await pattern(page, /Input gaps: 0 · Input disconnections: 1/)
    await firstIssue(page, "First issue · 0.400 s")
    await text(page, "The input connection ended at sequence 3.")
  }),
)

verify(
  "preserves guidance before source loss and rejects subsequent input",
  withPage(async page => {
    let value = recording()
    let source = value.sourceId
    await choose(
      page,
      {...value, inputs: value.inputs->Array.concat([disconnected(source), tick(source, 4, 401)])},
    )
    await incomplete(page)
    await pattern(page, /Inputs processed: 3 · Guidance changes: 1/)
    await pattern(page, /Input gaps: 0 · Input disconnections: 1/)
    await exactButton(page, "AoE")->Expect.target->Expect.visible
  }),
)

@val @scope("Array")
external generate: ({"length": int}, (unit, int) => 'value) => array<'value> = "from"
verify(
  "bounds guidance history while retaining the total count",
  withPage(async page => {
    let value = recording()
    let casts = generate({"length": 110}, (_, index) =>
      log(value.sourceId, index + 2, index * 10000, honey)
    )
    let inputs = [zone(value.sourceId, "4CB")]->Array.concat(casts)
    await choose(page, {...value, inputs})
    await finished(page)
    await pattern(page, /Inputs processed: 111 · Guidance changes: 110/)
    await row(page)->Expect.target->Expect.count(101)
    await row(page)->nth(1)->Expect.target->Expect.containsText("100.000")
  }),
)

let delayTask: unit => unit = %raw(`() => {
  const post = MessagePort.prototype.postMessage;
  MessagePort.prototype.postMessage = function (message, transferOrOptions) {
    setTimeout(() => {
      const options = Array.isArray(transferOrOptions) ? { transfer: transferOrOptions } : transferOrOptions;
      post.call(this, message, options);
    }, 100);
  };
}`)

verify(
  "cancels a long replay and keeps the replacement file's results",
  withPage(async page => {
    await Page.evaluate(page, delayTask)
    let value = recording()
    let inputs = generate({"length": 10000}, (_, index) => tick(value.sourceId, index + 1, index))
    let long = {...value, inputs}
    await choose(page, long)
    let cancel = exactButton(page, "Cancel replay")
    await Locator.click(cancel)
    await pattern(page, /Replay cancelled/)
    await choose(page, recording(~language="ko", ()))
    await finished(page)
    await pattern(page, /Inputs processed: 2 · Guidance changes: 1/)
    await Page.exactRole(page, "cell", "전체 공격")->Expect.target->Expect.count(1)
    await choose(page, long)
    await cancel->Expect.target->Expect.enabled
    await tab(page, "Plugin Log")->Locator.click
    await Page.exactRole(page, "tabpanel", "Plugin Log")->Expect.target->Expect.visible
    await tab(page, "Developer tools")->Locator.click
    await tab(page, "Replay recording")->Locator.click
    await exact(page, "Choose a recording to inspect.")
    await Page.byRole(page, "table", {})->Expect.target->Expect.count(0)
  }),
)

verify(
  "rejects oversized files before parsing them",
  withPage(async page => {
    await input(page)->upload({
      name: "oversized.json",
      mimeType: "application/json",
      buffer: allocate(20000001),
    })
    await exact(page, "The file exceeds the 20 MB import limit.")
    await Page.byRole(page, "table", {})->Expect.target->Expect.count(0)
  }),
)

verify(
  "reports zero inputs for a valid recording without observations",
  withPage(async page => {
    let value = recording()
    await choose(page, {...value, inputs: []})
    await finished(page)
    await text(
      page,
      "Inputs processed: 0 · Guidance changes: 0 · Content failures: 0 · Input gaps: 0",
    )
  }),
)

verify(
  "keeps guidance and the first issue when a later input rejects the recording",
  withPage(async page => {
    let value = recording()
    let source = value.sourceId
    await choose(
      page,
      {...value, inputs: value.inputs->Array.concat([tick(source, 4, 300), tick(source, 4, 400)])},
    )
    await incomplete(page)
    await text(
      page,
      "Inputs processed: 3 · Guidance changes: 1 · Content failures: 0 · Input gaps: 1",
    )
    await exactButton(page, "AoE")->Expect.target->Expect.visible
    await button(page, "Go to first issue")->Locator.click
    await text(page, "Input gap detected at sequence 4.")
  }),
)

verify(
  "identifies absent display text for a guidance cue with speech and effects",
  withPage(async page => {
    let value = recording()
    let source = value.sourceId
    await choose(
      page,
      {
        ...value,
        encounterIds: ["summerford"],
        inputs: [
          zone(source, "86"),
          echo(source, 2, 100, "rangbot start"),
          echo(source, 3, 300, "rangbot audio"),
          tick(source, 4, 400),
        ],
      },
    )
    await finished(page)
    await exactButton(page, "No on-screen message")->Locator.click
    await text(page, "Speech text · Audio check ready")
  }),
)
