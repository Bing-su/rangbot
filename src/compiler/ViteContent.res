type configuration = {root: string}
type invocation = {command: string, mode: string}
type environment = {mode: string}
type context
type hash
type filter = {id: RegExp.t}
type loader = {filter: filter, handler: string => option<string>}
type hooks = {
  name: string,
  apply: (configuration, invocation) => bool,
  enforce: string,
  configResolved: configuration => unit,
  load: loader,
}
type plugin
external plugin: hooks => plugin = "%identity"

type globOptions = {cwd: string}
@module("node:fs") external exists: string => bool = "existsSync"
@module("node:fs") external glob: (string, globOptions) => array<string> = "globSync"
@module("node:fs")
external readFile: (string, @as("utf8") _) => string = "readFileSync"
@module("node:path") external join: (string, string) => string = "join"
@module("node:path") external dirname: string => string = "dirname"
@module("vite-plus") external normalizePath: string => string = "normalizePath"
@module("node:crypto") external sha256: @as("sha256") _ => hash = "createHash"
@send external updateHash: (hash, string) => hash = "update"
@send external digestHex: (hash, @as("hex") _) => string = "digest"
@send external sorted: array<string> => array<string> = "sort"
@val @scope("Object") external fromEntries: array<(string, 'value)> => dict<'value> = "fromEntries"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@get external environment: context => environment = "environment"
@send external watch: (context, string) => unit = "addWatchFile"
@get external timelinePlan: TimelineTranslations.compiled => TimelineCompiler.plan = "plan"

// Vite passes the file loader's context as its JavaScript receiver.
let withContext: ((context, string) => option<string>) => string => option<string> = %raw(
  "callback => function(id) { return callback(this, id); }"
)

type bundleTimeline = {sha256: string, plan: TimelineCompiler.plan}
type assets = {
  catalogs: ContentCatalog.catalogs,
  messageContract: ContentCompiler.contract,
  timeline: option<bundleTimeline>,
}

let renderLoader = (globals, encounters) =>
  "\nimport { mergeCatalogs } from \"#src/compiler/ContentCompiler.res.js\";\n" ++
  "import { createCompiled } from \"#src/engine/timeline/TimelineDocument.res.js\";\n" ++
  "const globals = JSON.parse(" ++
  stringify(stringify(globals)) ++
  ");\n" ++
  "const encounters = " ++
  stringify(encounters) ++
  ";\n" ++
  "export function loadEncounterAssets(directory) {\n" ++
  "  const { catalogs, messageContract, timeline } = JSON.parse(encounters[directory]);\n" ++
  "  return {\n" ++
  "    catalogs: mergeCatalogs(catalogs, globals), messageContract,\n" ++
  "    timeline: timeline && createCompiled({ sha256: timeline.sha256 }, timeline.plan),\n" ++
  "  };\n" ++ "}\n"

let loadAll = (context, contentRoot) => {
  let read = file => {
    watch(context, file)
    readFile(file)
  }
  let sources = folder =>
    ContentCatalog.readCatalogs({
      en: read(join(folder, "en.toml")),
      ko: read(join(folder, "ko.toml")),
    })
  let globals = sources(join(contentRoot, "global"))
  let directories =
    glob("encounters/**/*Encounter.res", {cwd: contentRoot})
    ->Array.map(file => normalizePath(dirname(file)))
    ->Set.fromArray
    ->Set.values
    ->Array.fromIterator
    ->sorted
  let entries = directories->Array.map(entry => {
    let directory = "./" ++ entry
    let folder = join(contentRoot, directory)
    let file = join(folder, "timeline.kdl")

    // Watching the directory in build --watch also picks up newly created timelines.
    if environment(context).mode == "build" {
      watch(context, folder)
    }
    let catalogs = sources(folder)
    let source = exists(file) ? Some(read(file)) : None
    let compiled = ContentCompiler.compileContent(catalogs, globals, source)
    let timeline = switch (source, compiled.timeline) {
    | (Some(source), Some(timeline)) =>
      Some({sha256: sha256()->updateHash(source)->digestHex, plan: timelinePlan(timeline)})
    | _ => None
    }
    let assets: assets = {catalogs, messageContract: compiled.messageContract, timeline}
    (directory, stringify(assets))
  })
  renderLoader(globals, fromEntries(entries))
}

// Replace the asset loader while using the same encounter definitions in both builds.
let precompiledContentPlugin = () => {
  let root = ref("")
  plugin({
    name: "rangbot-precompiled-content",
    apply: (_config, invocation) =>
      invocation.mode != "runtime-content" &&
        (invocation.command == "build" || invocation.mode == "test"),
    enforce: "pre",
    configResolved: config => root := config.root,
    load: {
      filter: {id: /\/src\/content\/EncounterAssets\.res\.js$/},
      handler: withContext((context, id) => {
        let contentRoot = join(root.contents, "src/content")
        if normalizePath(id) == normalizePath(join(contentRoot, "EncounterAssets.res.js")) {
          Some(loadAll(context, contentRoot))
        } else {
          None
        }
      }),
    },
  })
}
