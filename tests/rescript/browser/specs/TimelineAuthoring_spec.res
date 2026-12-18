open BrowserTest
module Recording = TimelineRecordingCodec
module Hash = BuildRevision

type file = {name: string, mimeType: string, buffer: Hash.buffer}
@send external upload: (locator, file) => promise<unit> = "setInputFiles"
@val @scope("JSON") external parse: string => unknown = "parse"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@module("node:fs/promises")
external readText: (string, @as("utf8") _) => promise<string> = "readFile"
@module("node:fs/promises") external read: string => promise<Hash.buffer> = "readFile"
@module("node:buffer") @scope("Buffer") external bytes: string => Hash.buffer = "from"
@val @scope("document") external documentElement: node = "documentElement"
@get external scrollWidth: node => int = "scrollWidth"
@get external recording: unknown => unknown = "recording"
external raw: 'value => unknown = "%identity"

let widthInPage = () => scrollWidth(documentElement)
let projection = (hash, recording) =>
  {"version": 1, "timeline_sha256": hash, "recording": recording}
let attach = (page, name, body) =>
  Page.label(page, "Normalized recording JSON")->upload({
    name,
    mimeType: "application/json",
    buffer: bytes(stringify(body)),
  })
let diagnostics = page => Page.exactRole(page, "tab", "Diagnostics")
let authoring = page => Page.exactRole(page, "tab", "Timeline authoring")
let declarations = page => Page.role(page, "region", "Timeline declarations")

[320, 1024]->Array.forEach(width => {
  verify(
    "inspects declarations and bounded replay at " ++ Int.toString(width) ++ "px",
    withPage(async page => {
      let source = await readText("tests/fixtures/fflogs/r12s-p2-observations.json")
      let fixture = ZodSchema.parse(Recording.recordingSchema, source->parse->recording)
      // The cast-only projection omits the packet that opens P2.
      let phaseEntry: Recording.observation = {
        atMs: 0.0,
        kind: "ActorControl",
        fields: dict{"command": "80000027", "data0": "15", "data1": "02", "data2": "330A"},
      }
      let input = {...fixture, observations: [phaseEntry]->Array.concat(fixture.observations)}
      let errors = Page.errorLog(page)
      await Page.resize(page, {width, height: 800})
      await step(
        "Inspect the source declarations",
        async () => {
          await Page.gotoWith(page, "/", {waitUntil: DomContentLoaded})
          await diagnostics(page)->Locator.click
          if !(await authoring(page)->Locator.visible) {
            await Page.exactRole(page, "tab", "Developer tools")->Locator.click
          }
          await authoring(page)->Locator.click
          await Page.role(page, "button", "Inspect R12S example")->Locator.click
          await Locator.byRole(declarations(page), "row", {})->Expect.target->Expect.count(340)
          await Page.label(page, "Find event or mechanic")->Locator.fill("reenactment-1")
          await declarations(page)->Expect.target->Expect.containsText("Reenactment 1")
        },
      )
      await attach(page, "wrong-projection.json", raw(projection("0"->String.repeat(64), input)))
      await Page.byRole(page, "alert", {})->Expect.target->Expect.containsText("different timeline")
      await Page.label(page, "Normalized recording JSON")->Expect.target->Expect.hasValue("")
      let source = await read("src/content/encounters/07-dt/raids/r12s/timeline.kdl")
      let sha = Hash.sha256()
      Hash.updateHash(sha, source)
      let hash = Hash.finish(sha)
      let payload = width == 320 ? raw(projection(hash, input)) : raw(input)
      await attach(page, "observations.json", payload)
      await Page.byText(page, Label("observations.json"), {exact: true})
      ->Expect.target
      ->Expect.visible
      let cutoff = Page.label(page, "Observation cutoff (ms)")
      await cutoff->Locator.fill("30000")
      await cutoff->Locator.press("Tab")
      await Page.byText(page, Label("Phase at cutoff"), {exact: false})
      ->Expect.target
      ->Expect.containsText("p2/main")
      Expect.equal(await Page.evaluate(page, widthInPage), width)
      Expect.equal(errors, [])
    }),
  )
})
