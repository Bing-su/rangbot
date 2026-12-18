open BrowserTest
module Settings = BrowserSettingsFixture
type event
type handler = event => unit
type layout = {
  family: string,
  group: string,
  opcode: int,
  minimumPayloadBytes: int,
  actualPayloadBytes: Null.t<int>,
  decodeLogId: Null.t<int>,
  decodeRejected: int,
  firstSequence: Null.t<int>,
  lastMismatchBytes: Null.t<int>,
  lastSequence: Null.t<int>,
  lengthMismatches: int,
  noOutput: int,
  produced: int,
  queueRejected: int,
  queued: int,
  received: int,
}
type sample = {family: string, captureOnly: bool, matching: int, mismatched: int}
type inventory = {
  kind: string,
  build: string,
  region: string,
  groups: array<string>,
  captureOnlyGroups: array<string>,
  layouts: array<layout>,
}
@val external global: 'global = "globalThis"
@val @scope("Object") external define: ('global, string, 'value) => unit = "defineProperty"
@val external listen: (string, handler) => unit = "addEventListener"
@val external unlisten: (string, handler) => unit = "removeEventListener"
@val external dispatch: event => bool = "dispatchEvent"
@new external message: (@as("message") _, {"data": unknown}) => event = "MessageEvent"
@new external event: string => event = "Event"
@send external all: (locator, array<node> => 'value) => promise<'value> = "evaluateAll"
@send external rect: node => rectangle = "getBoundingClientRect"
@send external check: locator => promise<unit> = "check"
@send external press: (keyboard, string) => promise<unit> = "press"
@send external filter: (locator, {"hasText": string}) => locator = "filter"
@send external matches: (valueMatcher, 'value) => unit = "toMatchObject"
external raw: 'value => unknown = "%identity"

let stubs = () => {
  let make = (family, group, opcode, minimumPayloadBytes): layout => {
    family,
    group,
    opcode,
    minimumPayloadBytes,
    actualPayloadBytes: Null.null,
    decodeLogId: Null.null,
    decodeRejected: 0,
    firstSequence: Null.null,
    lastMismatchBytes: Null.null,
    lastSequence: Null.null,
    lengthMismatches: 0,
    noOutput: 0,
    produced: 0,
    queueRejected: 0,
    queued: 0,
    received: 0,
  }
  let countdown = make("Countdown", "Countdown", 594, 59)
  let self = make("ActorControlSelf", "ActorControlSelf", 633, 32)
  let ability = make("Ability1", "AbilityExtra", 101, 28)
  let layouts = [
    countdown,
    {
      ...self,
      actualPayloadBytes: Null.make(31),
      lastMismatchBytes: Null.make(31),
      lengthMismatches: 3,
      received: 3,
    },
    {...ability, actualPayloadBytes: Null.make(124), received: 1, produced: 1},
    make("Ability8", "AbilityExtra", 102, 630),
  ]
  let build = "2026.10.06.0000.0000"
  let region = "Korean"
  let inventory: inventory = {
    kind: "packetCaptureStatus",
    build,
    region,
    groups: ["Countdown", "ActorControlSelf", "AbilityExtra", "MapEffectSingle"],
    captureOnlyGroups: ["MapEffectSingle"],
    layouts,
  }
  let samples: array<sample> = [
    {family: "ActorControlSelf", captureOnly: false, matching: 0, mismatched: 3},
    {family: "MapEffectSingle", captureOnly: true, matching: 2, mismatched: 0},
    {family: "Ability1", captureOnly: false, matching: 2, mismatched: 1},
    {family: "Ability8", captureOnly: false, matching: 3, mismatched: 0},
  ]
  let post = data => dispatch(message({"data": data}))->ignore
  let update = status => {
    let layouts = layouts->Array.map(layout =>
      status == "Recording" && layout.family == "Countdown"
        ? {
            ...layout,
            received: 1,
            lengthMismatches: 1,
            actualPayloadBytes: Null.make(58),
            lastMismatchBytes: Null.make(58),
          }
        : layout
    )
    let samples = status == "Recording" || status == "Ready" ? samples : []
    post(
      raw({
        "kind": inventory.kind,
        "build": build,
        "region": region,
        "groups": inventory.groups,
        "captureOnlyGroups": inventory.captureOnlyGroups,
        "layouts": layouts,
        "status": status,
        "samples": samples,
      }),
    )
  }
  define(
    global,
    "chrome",
    {
      "configurable": true,
      "value": {
        "webview": {
          "addEventListener": (kind, callback) => listen(kind, callback),
          "removeEventListener": (kind, callback) => unlisten(kind, callback),
          "postMessage": command => {
            if command == "rangbot:capture:status" {
              update("Idle")
            } else if (
              command ==
                "rangbot:capture:start:" ++
                build ++
                ":" ++
                region ++ ":ActorControlSelf,Countdown,MapEffectSingle"
            ) {
              update("Recording")
            } else if command == "rangbot:capture:stop" {
              update("Ready")
            } else if command == "rangbot:capture:replay" {
              post(raw({"kind": "packetReplayStatus", "status": "Completed"}))
            } else if command == "rangbot:capture:save" {
              update("Saved")
            }
          },
        },
      },
    },
  )
}
let tab = (page, label) => Page.exactRole(page, "tab", label)
let captureTab = async (page, name, tools) => {
  if !(await tab(page, name)->Locator.visible) {
    await tab(page, tools)->Locator.click
  }
  await tab(page, name)->Locator.click
}
let button = (page, label) => Page.role(page, "button", label)
let dialog = (page, label) => Page.role(page, "dialog", label)
let text = (page, label) => Page.text(page, label)->Expect.target->Expect.visible
let escape = page => press(Page.keyboard(page), "Escape")
let positions = nodes => nodes->Array.map(node => rect(node).x)
let columnBounds = nodes =>
  nodes->Array.map(node => {
    let bounds = rect(node)
    (bounds.x, bounds.width)
  })
let rowBounds = nodes =>
  nodes->Array.map(node => {
    let bounds = rect(node)
    (bounds.y, bounds.height)
  })
let announce = () => dispatch(event("fixture-packet-inventory"))->ignore

verify(
  "shows the packet inventory and captures only the selected groups",
  withPage(async page => {
    await Page.init(page, stubs)
    await Page.goto(page, "/")
    // This mock has no surface transport. Wait for its error before measuring table positions.
    await text(page, "Could not update the game overlay.")
    await tab(page, "Diagnostics")->Locator.click
    await captureTab(page, "Packet capture", "Developer tools")
    await button(page, "Replay JSON…")->Expect.target->Expect.enabled

    let inventory = Page.role(page, "table", "Packet inventory")
    let capture = button(page, "Capture selected")
    let listRole = (role, label) => Locator.role(inventory, role, label)
    let row = name => Locator.byRole(inventory, "row", {name: Pattern(name)})
    let checkbox = listRole("checkbox", _)
    let map = /MapEffect \(single\)/
    await step("opens packet help independently of the decoder details", async () => {
      let helpButtons = inventory->Locator.byRole("button", {name: Pattern(/capture help$/)})
      let aligned = await all(helpButtons, positions)
      Expect.equal(aligned->Array.length, 4)
      Expect.equal(aligned->Set.fromArray->Set.size, 1)
      let help = listRole("button", "MapEffect (single) capture help")
      await help->Locator.press("Enter")
      let popover = dialog(page, "MapEffect (single) capture help")
      await popover->Expect.target->Expect.containsText("two separate bloom transitions")
      await escape(page)
      await popover->Expect.target->Expect.hidden
      await help->Expect.target->Expect.focused
      await inventory->Locator.exactRole("button", "Countdown capture help")->Locator.click
      await dialog(page, "Countdown capture help")
      ->Expect.target
      ->Expect.containsText("start a 10-second countdown")
      await escape(page)
      await capture->Expect.target->Expect.disabled
    })
    await step("shows evidence and unavailable layouts", async () => {
      await capture->Expect.target->Expect.disabled
      await row(/ActorControlSelf/)->Expect.target->Expect.containsText("Payload too short")
      await row(/AbilityExtra/)->Expect.target->Expect.containsText("Partial")
      await row(/Countdown/)->Expect.target->Expect.containsText("Not received")
      await checkbox("Select MapEffect (single)")->Expect.target->Expect.enabled
      await row(map)->Expect.target->Expect.containsText("Capture only")
      let variants = Locator.exactRole(inventory, "button", "AbilityExtra")
      await variants->Locator.press("Enter")
      await variants->Expect.target->Expect.attribute("aria-expanded", "true")
      await inventory
      ->Locator.byText(Label("Ability8"), {exact: true})
      ->Expect.target
      ->Expect.visible
      await inventory
      ->Locator.byRole("listitem", {})
      ->filter({"hasText": "Ability8"})
      ->Expect.target
      ->Expect.containsText("Not received")
    })
    await step("selects and clears capturable packets", async () => {
      let selectAll = checkbox("Select all capturable packets")
      await checkbox("Select Countdown")->check
      await selectAll->Expect.target->Expect.attribute("aria-checked", "mixed")
      await Locator.click(selectAll)
      await text(page, "4 selected")
      await checkbox("Select MapEffect (single)")->Expect.target->Expect.checked
      await checkbox("Clear packet selection")->Locator.click
      await capture->Expect.target->Expect.disabled
    })
    await step("starts recording without moving the inventory", async () => {
      await checkbox("Select ActorControlSelf")->check
      await checkbox("Select Countdown")->check
      await checkbox("Select MapEffect (single)")->check
      let top = async () => (await Locator.box(inventory))->Null.toOption->Option.map(box => box.y)
      let columns = () => inventory->Locator.locate("thead th")->all(columnBounds)
      let rows = () => inventory->Locator.locate("tbody tr")->all(rowBounds)
      let tableTop = await top()
      let columnSizes = await columns()
      let rowSizes = await rows()
      await Locator.click(capture)
      await text(page, "Recording packets…")
      await text(page, "0 matching · 3 mismatched")
      await row(map)
      ->Locator.role("button", "Captured samples · MapEffect (single)")
      ->Expect.target
      ->Expect.text("2")
      Expect.equal(await top(), tableTop)
      Expect.equal(await columns(), columnSizes)
      Expect.equal(await rows(), rowSizes)
      await row(/AbilityExtra/)->Expect.target->Expect.containsText("5 matching · 1 mismatched")
    })
    await step("shows individual variant counts without expanding the table", async () => {
      let name = "Captured samples · AbilityExtra"
      let sample = Locator.exactRole(inventory, "button", name)
      let bounds = (await Locator.box(inventory))->Null.toOption->Option.getOrThrow
      await Locator.click(sample)
      let details = dialog(page, name)
      await details->Expect.target->Expect.containsText("Ability1 · 2 matching · 1 mismatched")
      await details->Expect.target->Expect.containsText("Ability8 · 3 matching · 0 mismatched")
      // Popover focus can change position while preserving table size.
      (await Locator.box(inventory))
      ->Expect.value
      ->matches({"width": bounds.width, "height": bounds.height})
      await escape(page)
      await sample->Expect.target->Expect.focused
    })
    await step("keeps the stopped sample available for saving and replay", async () => {
      await Page.exactRole(page, "button", "Stop capture")->Locator.click
      await text(page, "Capture stopped. Save or discard.")
      await button(page, "Discard capture")->Locator.click
      await Page.byRole(page, "alertdialog", {})->Expect.target->Expect.visible
      await Page.exactRole(page, "button", "Cancel")->Locator.click
      await button(page, "Save capture")->Locator.click
      await text(page, "Capture saved.")
      await button(page, "Replay JSON…")->Locator.click
      await text(page, "Replay complete")
    })
    await step("uses the Korean duty name in capture help", async () => {
      await tab(page, "App settings")->Locator.click
      await Settings.chooseSetting(page, "Interface language", "한국어")
      await tab(page, "진단")->Locator.click
      await captureTab(page, "패킷 캡처", "개발자 도구")
      await Page.evaluate(page, announce)
      let name = "MapEffect (단일) 캡처 도움말"
      await button(page, name)->Locator.click
      await dialog(page, name)->Expect.target->Expect.containsText("젤레니아 토벌전")
    })
  }),
)
