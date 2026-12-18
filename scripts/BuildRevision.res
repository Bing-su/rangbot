type entry
type buffer
type hash
type graph
type socket
type server = {moduleGraph: graph, ws: socket}
type update = {file: string, server: server}
type hooks = {
  name: string,
  resolveId: string => option<string>,
  load: string => option<string>,
  handleHotUpdate: update => option<array<unit>>,
}
type plugin
external asPlugin: hooks => plugin = "%identity"
@module("node:fs") external exists: string => bool = "existsSync"
@module("node:fs") external read: string => buffer = "readFileSync"
@module("node:fs")
external children: (string, ~options: {"withFileTypes": bool}) => array<entry> = "readdirSync"
@module("node:path") external join: (string, string) => string = "join"
@module("node:path") external relative: (string, string) => string = "relative"
@module("node:path") external separator: string = "sep"
@get external name: entry => string = "name"
@send external isDirectory: entry => bool = "isDirectory"
@get external byteLength: buffer => int = "byteLength"
@module("node:crypto") external sha256: @as("sha256") _ => hash = "createHash"
@send external updateHash: (hash, 'value) => unit = "update"
@send external finish: (hash, @as("hex") _) => string = "digest"
@send external sorted: array<string> => array<string> = "sort"
@send external invalidate: graph => unit = "invalidateAll"
@send external notify: (socket, {"type": string}) => unit = "send"
@val @scope("JSON") external json: 'value => string = "stringify"

let rootInputs = [
  "package.json",
  "bun.lock",
  "vite.config.mjs",
  "rescript.json",
  "index.html",
  "scripts/BuildRevision.res",
  "scripts/ViteConfig.res",
]
let virtualId = "virtual:rangbot-build"
let resolvedId = "\x00" ++ virtualId
let portablePath = (root, file) => relative(root, file)->String.split(separator)->Array.join("/")
let isTest = name => name->String.endsWith("_test.res") || name->String.endsWith("_test.resi")
let generated = name => name->String.endsWith(".res.js")

let rec sourceFiles = directory =>
  children(directory, ~options={"withFileTypes": true})->Array.flatMap(entry => {
    let name = name(entry)
    let path = join(directory, name)
    if name == "__snapshots__" || isTest(name) || generated(name) {
      []
    } else if entry->isDirectory {
      sourceFiles(path)
    } else {
      [path]
    }
  })

let sourceRevision = root => {
  let paths =
    rootInputs
    ->Array.map(join(root, _))
    ->Array.concat(sourceFiles(join(root, "src")))
  let assets = join(root, "public")
  let paths = exists(assets) ? paths->Array.concat(sourceFiles(assets)) : paths
  let hash = sha256()
  paths
  ->Array.map(portablePath(root, _))
  ->sorted
  ->Array.forEach(name => {
    let bytes = read(join(root, name))
    hash->updateHash(json((name, bytes->byteLength)))
    hash->updateHash(bytes)
  })
  "source-sha256:" ++ finish(hash)
}

let buildRevisionPlugin = root =>
  asPlugin({
    name: "rangbot-build-revision",
    resolveId: id => id == virtualId ? Some(resolvedId) : None,
    load: id =>
      id == resolvedId
        ? Some("export const buildRevision = " ++ json(sourceRevision(root)) ++ ";")
        : None,
    handleHotUpdate: ({file, server}) => {
      let name = portablePath(root, file)
      if isTest(name) || generated(name) || name->String.includes("/__snapshots__/") {
        None
      } else if (
        name->String.startsWith("src/") ||
        name->String.startsWith("public/") ||
        rootInputs->Array.includes(name)
      ) {
        // The session must capture one source revision, including after a hot update.
        server.moduleGraph->invalidate
        server.ws->notify({"type": "full-reload"})
        Some([])
      } else {
        None
      }
    },
  })
