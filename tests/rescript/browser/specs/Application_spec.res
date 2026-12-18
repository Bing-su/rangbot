open BrowserTest
module Bridge = BridgeHostFixture
module Host = SurfaceHostFixture

type request
@send external onRequest: (page, @as("request") _, request => unit) => unit = "on"
@send external url: request => string = "url"
@send external texts: (matcher, array<string>) => promise<unit> = "toHaveText"
@module("node:fs") external readText: (string, @as("utf8") _) => string = "readFileSync"
@val @scope("JSON") external parse: string => unknown = "parse"
let spikeCounts = readText("tests/fixtures/spike-counts.json")->parse

type packetCounts = {"packetProfile": string}
@val @scope("Object")
external countsWith: (dict<unit>, unknown, packetCounts) => unknown = "assign"

let exact = (page, label) => Page.byText(page, Label(label), {exact: true})
let tab = (page, name) => Page.exactRole(page, "tab", name)
let section = page => Page.byRole(page, "complementary", {})
let diagnostics = page => tab(page, "Diagnostics")->Locator.click
let stopped = page => Page.text(page, "Live input stopped.")
let waiting = page => Page.text(page, "Waiting for an alert.")
let send = (page, value) => Host.sendInput(page, Host.raw(value))
let start = (page, sourceId) => send(page, {"kind": "inputStarted", "sourceId": sourceId})
let zone = (page, sourceId) =>
  send(
    page,
    {"kind": "zoneSnapshot", "sourceId": sourceId, "sequence": 1, "elapsedMs": 0, "zoneId": "86"},
  )
let log = (page, sourceId, sequence, elapsedMs, line) =>
  send(
    page,
    {
      "kind": "log",
      "imported": false,
      "sourceId": sourceId,
      "sequence": sequence,
      "elapsedMs": elapsedMs,
      "line": line,
    },
  )
let localJob = (page, sourceId, sequence, elapsedMs, job) =>
  send(
    page,
    {
      "kind": "playerSnapshot",
      "sourceId": sourceId,
      "sequence": sequence,
      "elapsedMs": elapsedMs,
      "playerId": "10000001",
      "playerName": "Player",
      "job": job,
    },
  )

verify(
  "starts on one bow and shows the repository job without a territory change",
  withPage(async page => {
    // Freeze before navigating so startup sees a consistent clock.
    await Clock.freeze(page, "2026-11-07T12:00:00Z", "2026-11-07T13:00:00Z")
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    await Page.exactRole(page, "heading", "Rangbot")->Expect.target->Expect.visible
    let source = "cold-start"
    await start(page, source)
    await zone(page, source)
    await localJob(page, source, 2, 1, 23)
    await send(page, {"kind": "tick", "sourceId": source, "sequence": 3, "elapsedMs": 5000})
    await log(
      page,
      source,
      4,
      5001,
      "00|2026-11-07T12:00:00.000+09:00|001D||Player가 나무인형에게 공손하게 인사합니다.|0",
    )
    // The first mechanic is processed before the optional diagnostics load.
    await diagnostics(page)
    let gather =
      Page.role(page, "region", "Live alerts")->Locator.byText(
        Label("Gather at center"),
        {exact: true},
      )
    await gather->Expect.target->Expect.visible
    await log(page, source, 5, 5002, "[12:00:00.000] ChatLog 00:0038::rangbot role")
    await Page.byText(page, Pattern(/Job: Bard.*Role: DPS/i), {})->Expect.target->Expect.visible
    await localJob(page, source, 6, 5003, 24)
    await log(page, source, 7, 5004, "[12:00:00.000] ChatLog 00:0038::rangbot role")
    await Page.byText(page, Pattern(/Job: White Mage.*Role: Healer/i), {})
    ->Expect.target
    ->Expect.visible
    await gather->Expect.target->Expect.visible
  }),
)

verify(
  "loads diagnostic controls only when their tab opens",
  withPage(async page => {
    let requests = []
    onRequest(page, request => {
      let path = url(request)
      if path->String.includes("/lib/diagnostics/DiagnosticsPage.res.js") {
        requests->Array.push(path)->ignore
      }
    })
    await Page.goto(page, BrowserServers.sourceUrl ++ "/")
    await Page.exactRole(page, "heading", "Rangbot")->Expect.target->Expect.visible
    Expect.equal(requests->Array.length, 0)
    await diagnostics(page)
    await tab(page, "Full Test")->Expect.target->Expect.visible
    Expect.equal(requests->Array.length, 1)
  }),
)

verify(
  "opens the application",
  withPage(async page => {
    await Clock.install(page)
    await Page.goto(page, "/")
    await Page.role(page, "heading", "Rangbot")->Expect.target->Expect.visible
    await tab(page, "Encounter")->Expect.target->Expect.attribute("aria-selected", "true")
    await tab(page, "App settings")->Locator.press("ArrowDown")
    await Page.text(page, "Encounter data loaded.")->Expect.target->Expect.visible
  }),
)

verify(
  "shows multiple occurrences of the same mechanic",
  withPage(async page => {
    await Page.goto(page, BrowserServers.sourceUrl ++ "/tests/browser/timeline.html")
    await Page.role(page, "list", "Timeline")
    ->Locator.byRole("listitem", {})
    ->Expect.target
    ->texts(["Repeated attack 10", "Repeated attack 20"])
  }),
)

verify(
  "accepts valid experimental host counts and ignores invalid messages",
  withPage(async page => {
    await Bridge.setup(page, NoPost)
    await Page.goto(page, "/")
    await diagnostics(page)
    let overlay = Page.exactRole(page, "tabpanel", "Full Test")
    await section(page)
    ->Locator.byText(Label("Waiting for ACT. Check the plugin is enabled."), {exact: true})
    ->Locator.first
    ->Expect.target
    ->Expect.visible
    await Host.sendInput(page, spikeCounts)
    await overlay->Locator.text("Input bridge unavailable")->Expect.target->Expect.visible
    await Page.role(page, "button", "Diagnostics · Input bridge unavailable")
    ->Expect.target
    ->Expect.visible
    await overlay->Locator.text("Packet profile active")->Expect.target->Expect.visible
    await Host.sendInput(
      page,
      countsWith(Dict.make(), spikeCounts, {"packetProfile": "ProfileUnavailable"}),
    )
    await overlay->Locator.text("No packet profile")->Expect.target->Expect.visible
    await overlay
    ->Locator.text("Zone / cast · Network 1/2 · Parsed 0/0")
    ->Expect.target
    ->Expect.visible
    await send(page, {"imported": 2, "kind": "spikeCounts", "live": -1})
    await overlay->Locator.text("Live 5 · Imported 2")->Expect.target->Expect.visible
  }),
)

verify(
  "requests positioning and reflects the host's lock state",
  withPage(async page => {
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    await Host.sendInput(page, spikeCounts)
    let move = Page.role(page, "button", "Move / resize overlay")
    let commands = () => Page.evaluate(page, Bridge.posted)
    await Locator.click(move)
    await Expect.poll(commands)->Expect.pollContains("rangbot:position:on")
    await send(page, {"kind": "positionStatus", "surface": "timeline", "enabled": true})
    await Page.role(page, "button", "Finish positioning")->Locator.click
    await Expect.poll(commands)->Expect.pollContains("rangbot:position:off")
    await send(page, {"kind": "positionStatus", "surface": "timeline", "enabled": false})
    await move->Expect.target->Expect.visible
  }),
)

verify(
  "reports a connection request that receives no response",
  withPage(async page => {
    await Clock.install(page)
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    await diagnostics(page)
    await Clock.advance(page, 4000)
    await stopped(page)->Expect.target->Expect.visible
    await Page.role(page, "tab", "Plugin Log")->Locator.click
    await Page.text(page, "Input heartbeat timed out; session cleared.")
    ->Expect.target
    ->Expect.visible
  }),
)

verify(
  "fails closed when the host heartbeat stops",
  withPage(async page => {
    await Clock.install(page)
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    await section(page)
    ->Locator.byText(Label("Connecting to input"), {exact: true})
    ->Expect.target
    ->Expect.visible
    await diagnostics(page)
    await start(page, "act-1")
    await exact(page, "Waiting for game input")->Expect.target->Expect.visible
    await Page.text(page, "Waiting for zone data.")->Expect.target->Expect.visible
    await Clock.advance(page, 4000)
    await stopped(page)->Expect.target->Expect.visible
    await exact(page, "Input disconnected")->Expect.target->Expect.visible
  }),
)

verify(
  "reconnects after source loss and ignores records from the lost source",
  withPage(async page => {
    await Clock.install(page)
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    await diagnostics(page)
    let requests = () => Expect.poll(() => Page.evaluate(page, Bridge.starts))
    await requests()->Expect.pollSame(1)
    let late = () => log(page, "act-a", 3, 2, "[12:00:00.000] Territory 01:86:Middle La Noscea")
    await step("clear the lost source and let its heartbeat expire", async () => {
      await start(page, "act-a")
      await zone(page, "act-a")
      await waiting(page)->Expect.target->Expect.visible
      await send(page, {"elapsedMs": 1, "kind": "sourceLost", "sequence": 2, "sourceId": "act-a"})
      await stopped(page)->Expect.target->Expect.visible
      // A late log must leave the original heartbeat deadline in place.
      await Clock.advance(page, 2000)
      await late()
      await stopped(page)->Expect.target->Expect.visible
      await Clock.advance(page, 2000)
      await stopped(page)->Expect.target->Expect.visible
    })
    await Host.sendInput(page, spikeCounts)
    await requests()->Expect.pollSame(2)
    await start(page, "act-b")
    await late()
    await Page.text(page, "Waiting for zone data.")->Expect.target->Expect.visible
    await zone(page, "act-b")
    await waiting(page)->Expect.target->Expect.visible
    await step("retries a rejected record without restarting the tab", async () => {
      await log(page, "act-b", 2, 1, "20|broken")
      await stopped(page)->Expect.target->Expect.visible
      await Clock.advance(page, 4000)
      await Host.sendInput(page, spikeCounts)
      await requests()->Expect.pollSame(3)
      await Page.role(page, "button", "Diagnostics · Connecting to input")
      ->Expect.target
      ->Expect.visible
      await stopped(page)->Expect.target->Expect.count(0)
      await start(page, "act-c")
      await zone(page, "act-c")
      await waiting(page)->Expect.target->Expect.visible
      await stopped(page)->Expect.target->Expect.count(0)
    })
  }),
)
