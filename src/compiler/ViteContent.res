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
  resolveId: string => option<string>,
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
@val @scope("JSON") external stringify: 'value => string = "stringify"
@get external environment: context => environment = "environment"
@send external watch: (context, string) => unit = "addWatchFile"

// Vite passes the file loader's context as its JavaScript receiver.
let withContext: ((context, string) => option<string>) => string => option<string> = %raw(
  "callback => function(id) { return callback(this, id); }"
)

type bytes
@module("node:zlib")
external compress: (string, @as(json`{"level":9}`) _) => bytes = "deflateRawSync"
@send external base64: (bytes, @as("base64") _) => string = "toString"

// Keep compiled data independent of the loader's runtime imports so UI changes
// do not invalidate the largest asset in the production build.
let dataId = "virtual:rangbot-encounter-data"
let resolvedDataId = "\x00" ++ dataId

let dataPattern = RegExp.fromString(dataId ++ "$")
let loaderPattern = RegExp.fromString("/src/content/EncounterAssets\\.res\\.js$|" ++ dataId ++ "$")

let renderData = (globals, encounters) =>
  "export const globals = JSON.parse(" ++
  stringify(stringify(globals)) ++
  ");\nexport const encounters = " ++
  stringify(encounters) ++ ";\n"

let loaderSource =
  "import { globals, encounters } from " ++
  stringify(dataId) ++
  ";\n" ++
  "import { load } from \"#src/compiler/BundledContent.res.js\";\n" ++ "export const loadEncounterAssets = directory => load(globals, encounters, directory);\n"

// The runtime imports generated modules, but the build compiles sibling assets
// from source directories. Never publish a bundle with different inventories.
let encounterDirectories = paths => {
  let files = Set.fromArray(paths)
  let directories = Set.make()
  paths->Array.forEach(path => {
    let directory = normalizePath(dirname(path))
    if path->String.endsWith("Encounter.res") {
      if directories->Set.has(directory) {
        JsError.throwWithMessage("Multiple encounter modules in " ++ directory)
      }
      directories->Set.add(directory)
      if !(files->Set.has(path ++ ".js")) {
        JsError.throwWithMessage("Missing compiled encounter: " ++ path ++ ".js")
      }
    } else if (
      path->String.endsWith("Encounter.res.js") &&
        !(files->Set.has(path->String.slice(~start=0, ~end=-3)))
    ) {
      JsError.throwWithMessage("Stale compiled encounter: " ++ path)
    }
  })
  paths->Array.forEach(path => {
    if !(directories->Set.has(normalizePath(dirname(path)))) {
      JsError.throwWithMessage("Missing *Encounter.res beside " ++ path)
    }
  })
  directories->Set.values->Array.fromIterator->sorted
}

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
    glob(
      "encounters/**/{*Encounter.res,*Encounter.res.js,en.toml,ko.toml,timeline.kdl}",
      {cwd: contentRoot},
    )
    ->Array.map(normalizePath)
    ->encounterDirectories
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
    let timeline: option<BundledContent.timeline> = switch (source, compiled.timeline) {
    | (Some(source), Some(timeline)) =>
      Some({
        sha256: sha256()->updateHash(source)->digestHex,
        compressedPlan: timeline.TimelineDocument.plan->stringify->compress->base64,
      })
    | _ => None
    }
    let assets: BundledContent.entry = {
      catalogs,
      parameters: compiled.messageContract
      ->Dict.toArray
      ->Array.filter(((_, parameters)) => parameters->Array.length > 0)
      ->Dict.fromArray,
      timeline,
    }
    (directory, stringify(assets))
  })
  renderData(globals, Dict.fromArray(entries))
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
    resolveId: id => id == dataId ? Some(resolvedDataId) : None,
    load: {
      filter: {id: loaderPattern},
      handler: withContext((context, id) => {
        let contentRoot = join(root.contents, "src/content")
        if id == resolvedDataId {
          Some(loadAll(context, contentRoot))
        } else if normalizePath(id) == normalizePath(join(contentRoot, "EncounterAssets.res.js")) {
          Some(loaderSource)
        } else {
          None
        }
      }),
    },
  })
}
