type hash
@module("node:crypto") external sha256: @as("sha256") _ => hash = "createHash"
@send external update: (hash, string) => hash = "update"
@send external digest: (hash, @as("hex") _) => string = "digest"

let sources: dict<
  string,
> = %raw(`import.meta.glob("/src/content/encounters/**/{en.toml,ko.toml,timeline.kdl}", {
  eager: true,
  query: "?raw",
  import: "default",
})`)
let modules: dict<unit> = %raw(`import.meta.glob("/src/content/encounters/**/*Encounter.res.js")`)
@val external mode: string = "import.meta.env.MODE"
@module("vite-plus/test") @scope("it")
external skipIf: bool => (string, unit => unit, int) => unit = "skipIf"

let directoryFor = file => file->String.slice(~start=0, ~end=file->String.lastIndexOf("/"))
let catalogAt = (path, locale) =>
  sources
  ->Dict.get(path ++ "/" ++ locale ++ ".toml")
  ->Option.getOrThrow(~message="Missing catalogs in " ++ path)
let equal = LogTest.equal

modules
->Dict.keysToArray
->Array.map(directoryFor)
->Array.forEach(path => {
  let label = path->String.replace("/src/content/", "../content/")
  let test = skipIf(mode != "test")
  test(
    `loads the same catalogs, parameters and timeline plan with a source hash for ${label}`,
    () => {
      let directory = path->String.replace("/src/content/", "./")
      let content = ContentCatalog.readCatalogs({
        en: catalogAt(path, "en"),
        ko: catalogAt(path, "ko"),
      })
      let source = sources->Dict.get(path ++ "/timeline.kdl")
      let expected = ContentCompiler.compileContent(
        content,
        GlobalCatalogs.readGlobalCatalogs(),
        source,
      )
      let actual = EncounterAssets.loadEncounterAssets(directory)
      equal(actual.catalogs, expected.catalogs)
      let first = actual.timeline
      equal(first === actual.timeline, true)
      equal(actual.messageContract, expected.messageContract)
      equal(
        actual.timeline->Option.map(timeline => timeline.TimelineDocument.plan),
        expected.timeline->Option.map(timeline => timeline.TimelineDocument.plan),
      )
      equal(
        actual.timeline->Option.map(timeline => timeline.TimelineDocument.source),
        source->Option.map(source => {"sha256": sha256()->update(source)->digest}),
      )
    },
    5000,
  )
})

Vitest.verify(
  "reads settings without compiling the message contract or timeline and caches absent plans",
  () => {
    let calls = []
    let catalogs = GlobalCatalogs.readGlobalCatalogs()
    let assets = ContentCompiler.lazyContent(
      catalogs,
      ~messageContract=() => {
        calls->Array.push("contract")->ignore
        dict{}
      },
      ~timeline=() => {
        calls->Array.push("timeline")->ignore
        None
      },
    )
    equal(assets.catalogs === catalogs, true)
    equal(calls, [])
    equal(assets.messageContract, dict{})
    equal(assets.messageContract, dict{})
    equal(calls, ["contract"])
    equal(assets.timeline, None)
    equal(assets.timeline, None)
    equal(calls, ["contract", "timeline"])
  },
)
