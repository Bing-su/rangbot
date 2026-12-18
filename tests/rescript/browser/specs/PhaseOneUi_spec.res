open BrowserTest
module Bridge = BridgeHostFixture
module Host = SurfaceHostFixture

type global
type clipboard = {"writeText": string => promise<unit>}
@val external global: global = "globalThis"
@val external navigator: global = "navigator"
@val @scope("globalThis") external denied: option<bool> = "denyCopy"
@val @scope("globalThis") external copied: string = "logCopy"
@val @scope("Reflect") external set: (global, string, 'value) => bool = "set"
@val @scope("Object") external define: (global, string, 'property) => unit = "defineProperty"
@new external jsError: string => exn = "Error"
@send external closest: (node, string) => Null.t<node> = "closest"
@val external text: 'value => string = "String"
let stubClipboard = () =>
  define(
    navigator,
    "clipboard",
    {
      "configurable": true,
      "value": (
        {
          "writeText": async text => {
            if denied === Some(true) {
              throw(jsError("Clipboard denied"))
            }
            set(global, "logCopy", text)->ignore
          },
        }: clipboard
      ),
    },
  )
let denyCopy = () => set(global, "denyCopy", true)->ignore
let copiedText = () => text(copied)
let nearestButton = node => closest(node, "button")

verify(
  "copies filtered logs, keeps summaries selectable, and reports clipboard failures",
  withPage(async page => {
    await Bridge.setup(page, Quiet)
    await Page.init(page, stubClipboard)
    await Page.goto(page, "/")
    await Host.sendInput(
      page,
      Host.raw({
        "kind": "pluginLog",
        "entries": [
          {"id": 1, "time": 1, "level": "info", "source": "connection", "code": "CONNECTION_ONLY"},
          {"id": 2, "time": 2, "level": "warning", "source": "packets", "code": "PACKET_WARNING"},
        ],
      }),
    )
    await Page.exactRole(page, "tab", "Diagnostics")->Locator.click
    await Page.role(page, "tab", "Plugin Log")->Locator.click
    let copy = Page.role(page, "button", "Copy filtered logs")
    await step("copy only the selected source and retain text selection", async () => {
      await Page.role(page, "combobox", "Source")->Locator.click
      await Page.exactRole(page, "option", "Packets")->Locator.click
      let summary =
        Page.role(page, "list", "Recent diagnostics")->Locator.locate("p")->Locator.first
      await summary->Expect.target->Expect.containsText("PACKET_WARNING")
      Expect.equal(await Locator.evaluate(summary, nearestButton), Null.null)
      await summary->Expect.target->Expect.css("color", Label("rgb(137, 96, 19)"))
      await Locator.click(copy)
      await Page.byText(page, Label("Copied"), {exact: true})->Expect.target->Expect.visible
      let value = await Page.evaluate(page, copiedText)
      value->Expect.value->Expect.contains("PACKET_WARNING")
      value->Expect.value->Expect.valueNot->Expect.contains("CONNECTION_ONLY")
    })
    await step("surface a denied clipboard and disable copying an empty result", async () => {
      await Page.evaluate(page, denyCopy)
      await Locator.click(copy)
      await Page.byText(page, Label("Copy failed"), {exact: true})->Expect.target->Expect.visible
      await Page.role(page, "combobox", "Level")->Locator.click
      await Page.exactRole(page, "option", "Error")->Locator.click
      await copy->Expect.target->Expect.disabled
    })
  }),
)

verify(
  "uses available settings width and keeps positioning actions still",
  withPage(async page => {
    await Clock.freeze(page, "2026-11-07T12:00:00Z", "2026-11-07T13:00:00Z")
    await Page.resize(page, {width: 1100, height: 760})
    await Bridge.setup(page, ReplyToPosition)
    await Page.goto(page, "/")
    await Host.sendInput(
      page,
      Host.raw({"kind": "spikeCounts", "live": 5, "imported": 2, "packetProfile": "Active"}),
    )
    let preview = Page.role(page, "img", "Example timeline and alert")
    let size = Page.role(page, "combobox", "Text and icon scale")
    let previewX = (await Locator.box(preview))->Null.toOption->Option.map(rect => rect.x)
    let sizeX = (await Locator.box(size))->Null.toOption->Option.mapOr(0.0, rect => rect.x)
    previewX->Expect.value->Expect.greater(sizeX)
    await Page.exactRole(page, "tabpanel", "Overlay")
    ->Expect.target
    ->Expect.not
    ->Expect.containsText("Packet profile")
    let move = Page.role(page, "button", "Move / resize overlay")
    await Locator.scroll(move)
    let before = await Locator.box(move)
    let finish = Page.role(page, "button", "Finish positioning")
    let cancel = Page.exactRole(page, "button", "Cancel")
    await Locator.click(move)
    Expect.equal(await Locator.box(finish), before)
    await cancel->Expect.target->Expect.visible
    await Locator.click(cancel)
    Expect.equal(await Locator.box(move), before)
    await cancel->Expect.target->Expect.hidden
  }),
)
