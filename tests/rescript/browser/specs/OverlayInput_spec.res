open BrowserTest
module Host = SurfaceHostFixture

module Bridge = BridgeHostFixture
@send external filter: (locator, {"hasText": string}) => locator = "filter"

let diagnostics = page => Page.exactRole(page, "tab", "Diagnostics")->Locator.click
let stopped = page => Page.text(page, "Live input stopped.")

verify(
  "keeps a recoverable roster error visible once after later inputs",
  withPage(async page => {
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    let source = "invalid-roster"
    await Host.sendInputs(
      page,
      [
        Host.raw({"kind": "inputStarted", "sourceId": source}),
        Host.raw({
          "kind": "zoneSnapshot",
          "zoneId": "86",
          "sequence": 1,
          "elapsedMs": 0,
          "sourceId": source,
        }),
        Host.raw({
          "kind": "overlayEvent",
          "sequence": 2,
          "elapsedMs": 1,
          "imported": false,
          "payload": "{\"type\":\"PartyChanged\",\"party\":\"invalid\"}",
          "sourceId": source,
        }),
        // Later observations preserve the diagnostic without reporting it again.
        Host.raw({"kind": "tick", "sequence": 3, "elapsedMs": 2, "sourceId": source}),
        Host.raw({
          "kind": "log",
          "sequence": 4,
          "elapsedMs": 3,
          "imported": false,
          "line": "[12:00:00.000] 261 105:Change:40000001:PosX:1",
          "sourceId": source,
        }),
        Host.raw({"kind": "tick", "sequence": 5, "elapsedMs": 4, "sourceId": source}),
      ],
    )
    await diagnostics(page)
    await stopped(page)->Expect.target->Expect.not->Expect.visible
    await Page.role(page, "tab", "Plugin Log")->Locator.click
    let log = Page.role(page, "list", "Recent diagnostics")
    await Locator.byRole(log, "listitem", {})
    ->filter({"hasText": "Input processing failed."})
    ->Expect.target
    ->Expect.count(1)
  }),
)

verify(
  "reports an invalid overlay IPC envelope instead of silently ignoring it",
  withPage(async page => {
    await Bridge.setup(page, Quiet)
    await Page.goto(page, "/")
    await diagnostics(page)
    let source = "invalid-overlay"
    await Host.sendInputs(
      page,
      [
        Host.raw({"kind": "inputStarted", "sourceId": source}),
        Host.raw({
          "kind": "overlayEvent",
          "elapsedMs": 0,
          "imported": false,
          "payload": {"gameVersion": "fixture", "type": "GameVersion"},
          "sequence": 1,
          "sourceId": source,
        }),
      ],
    )
    await stopped(page)->Expect.target->Expect.visible
  }),
)
