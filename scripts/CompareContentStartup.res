type entry
type bytes
type url = {pathname: string}
type request = {url?: string}
type response
type server
type address = {port: int}
type chromium
type browser
type page
type element
type elements
type document
type observer
type performanceEntry = {startTime: float}
type sizes = {bytes: float, gzipBytes: float, jsBytes: float, jsGzipBytes: float}
type build = {assets: Map.t<string, bytes>, sizes: sizes}
type served = {url: string, server: server, sizes: sizes}
type sample = {ms: float, chromium: string}
type variant = {name: string, build: served, samples: array<float>}
type result = {name: string, sizes: sizes, medianMs: float, p90Ms: float, samplesMs: array<float>}
type args = {positionals: array<string>}

@module("node:fs") external read: string => bytes = "readFileSync"
@module("node:fs")
external files: (string, {"recursive": bool, "withFileTypes": bool}) => array<entry> = "readdirSync"
@send external isFile: entry => bool = "isFile"
@get external name: entry => string = "name"
@get external parentPath: entry => string = "parentPath"
@get external size: bytes => float = "length"
@module("node:path") external join: (string, string) => string = "join"
@module("node:path") external relative: (string, string) => string = "relative"
@module("node:path") external extension: string => string = "extname"
@module("node:path") external separator: string = "sep"
@module("node:zlib") external gzip: bytes => bytes = "gzipSync"
@module("node:http") external createServer: ((request, response) => unit) => server = "createServer"
@send external onError: (server, @as("error") _, exn => unit) => unit = "once"
@send external listen: (server, int, string, unit => unit) => unit = "listen"
@send external address: server => Null.t<address> = "address"
@send external closeServer: server => unit = "close"
@send external headers: (response, int, dict<string>) => unit = "writeHead"
@send external finish: (response, option<bytes>) => unit = "end"
@new external url: (string, string) => url = "URL"
@module("node:util") external parseArgs: {"allowPositionals": bool} => args = "parseArgs"
@module("@playwright/test") external chromium: chromium = "chromium"
@send external launch: chromium => promise<browser> = "launch"
@send external version: browser => string = "version"
@send external closeBrowser: browser => promise<unit> = "close"
@send external page: (browser, {"locale": string}) => promise<page> = "newPage"
@send external init: (page, unit => unit) => promise<unit> = "addInitScript"
@send external pageErrors: (page, @as("pageerror") _, JsError.t => unit) => unit = "on"
@send external goto: (page, string) => promise<unit> = "goto"
@send external wait: (page, unit => bool) => promise<unit> = "waitForFunction"
@send external evaluate: (page, unit => option<float>) => promise<option<float>> = "evaluate"
@module("es-toolkit") external median: array<float> => float = "median"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val @scope("JSON") external pretty: ('data, @as(json`null`) _, @as(2) _) => string = "stringify"
@val external main: bool = "import.meta.main"

@val external document: document = "document"
@new external observer: ((array<unknown>, observer) => unit) => observer = "MutationObserver"
@send
external observe: (
  observer,
  document,
  {"subtree": bool, "childList": bool, "attributes": bool},
) => unit = "observe"
@send external disconnect: observer => unit = "disconnect"
@send external query: (document, string) => elements = "querySelectorAll"
@get external count: elements => int = "length"
@get_index external element: (elements, int) => element = ""
@get external textContent: element => string = "textContent"
@send external bounds: element => {"width": float} = "getBoundingClientRect"
@val @scope("performance") external mark: string => unit = "mark"
@val @scope("performance") external entries: string => array<performanceEntry> = "getEntriesByName"

let mime = Map.fromArray([
  (".html", "text/html; charset=utf-8"),
  (".js", "text/javascript; charset=utf-8"),
  (".css", "text/css; charset=utf-8"),
  (".svg", "image/svg+xml"),
  (".woff2", "font/woff2"),
  (".webm", "video/webm"),
])

let readBuild = directory => {
  let assets = Map.make()
  let sizes = ref({bytes: 0.0, gzipBytes: 0.0, jsBytes: 0.0, jsGzipBytes: 0.0})
  files(directory, {"recursive": true, "withFileTypes": true})->Array.forEach(entry => {
    if entry->isFile {
      let name = entry->name
      let file = join(entry->parentPath, name)
      let body = read(file)
      let path = "/" ++ relative(directory, file)->String.split(separator)->Array.join("/")
      let previous = sizes.contents
      let compressed = gzip(body)->size
      let js = name->String.endsWith(".js")
      sizes := {
          bytes: previous.bytes +. body->size,
          gzipBytes: previous.gzipBytes +. compressed,
          jsBytes: js ? previous.jsBytes +. body->size : previous.jsBytes,
          jsGzipBytes: js ? previous.jsGzipBytes +. compressed : previous.jsGzipBytes,
        }
      assets->Map.set(path, body)
    }
  })
  if !(assets->Map.has("/index.html")) {
    JsError.throwWithMessage("Missing index.html in " ++ directory)
  }
  {assets, sizes: sizes.contents}
}

let serveBuild = async directory => {
  let {assets, sizes} = readBuild(directory)
  let server = createServer((request, response) => {
    let {pathname} = url(request.url->Option.getOr("/"), "http://localhost")
    let name = pathname == "/" ? "/index.html" : pathname
    let body = assets->Map.get(name)
    response->headers(
      body->Option.isNone ? 404 : 200,
      Dict.fromArray([
        ("Content-Type", mime->Map.get(extension(name))->Option.getOr("application/octet-stream")),
        ("Cache-Control", "no-store"),
      ]),
    )
    response->finish(body)
  })
  await Promise.make((resolve, reject) => {
    server->onError(reject)
    server->listen(0, "127.0.0.1", resolve)
  })
  switch server->address->Null.toOption {
  | None => JsError.throwWithMessage("Missing local port")
  | Some(address) => {url: "http://127.0.0.1:" ++ Int.toString(address.port), server, sizes}
  }
}

let readyMark = () => {
  // Playwright serializes this callback. The DOM and performance objects belong to the page.
  let observer = observer((_, observer) => {
    let tabs = document->query("[role=\"tab\"][aria-selected=\"true\"]")
    if tabs->count > 0 {
      let tab = tabs->element(0)
      if tab->textContent->String.trim == "Encounter" && (tab->bounds)["width"] != 0.0 {
        observer->disconnect
        mark("encounter-tab-ready")
      }
    }
  })
  observer->observe(document, {"subtree": true, "childList": true, "attributes": true})
}
let ready = () => entries("encounter-tab-ready")->Array.length > 0
let readyTime = () => {
  let marks = entries("encounter-tab-ready")
  marks->Array.length > 0 ? Some((marks->Array.getUnsafe(0)).startTime) : None
}

let measurePage = async (browser, url) => {
  let page = await browser->page({"locale": "en-US"})
  await page->init(readyMark)
  let errors = []
  page->pageErrors(error => errors->Array.push(error->JsError.message))
  await page->goto(url)
  await page->wait(ready)
  if errors->Array.length > 0 {
    JsError.throwWithMessage(errors->Array.join("\n"))
  }
  let ms = switch await page->evaluate(readyTime) {
  | Some(ms) => ms
  | None => JsError.throwWithMessage("Missing startup measurement")
  }
  {ms, chromium: browser->version}
}
let measure = async url => {
  let browser = await chromium->launch
  let sample = try {
    await measurePage(browser, url)
  } catch {
  | error =>
    await browser->closeBrowser
    throw(error)
  }
  await browser->closeBrowser
  sample
}

let report = (variant: variant): result => {
  let sorted = variant.samples->Array.copy
  sorted->Array.sort(Float.compare)
  let p90 = Math.ceil(Int.toFloat(sorted->Array.length) *. 0.9)->Float.toInt - 1
  {
    name: variant.name,
    sizes: variant.build.sizes,
    medianMs: median(sorted),
    p90Ms: sorted->Array.getUnsafe(p90),
    samplesMs: variant.samples,
  }
}
let runSamples = async (baseline: variant, precompiled: variant) => {
  let chromium = ref("")
  let run = async (variant: variant, warmup) => {
    let sample = await measure(variant.build.url)
    chromium := sample.chromium
    if !warmup {
      variant.samples->Array.push(sample.ms)
    }
  }
  // Each navigation starts a fresh browser. Alternate order and discard the first pair.
  for pair in 0 to 20 {
    let (first, second) = mod(pair, 2) == 0 ? (baseline, precompiled) : (precompiled, baseline)
    await run(first, pair == 0)
    await run(second, pair == 0)
  }
  stdout(
    pretty({
      "chromium": chromium.contents,
      "results": [report(baseline), report(precompiled)],
    }) ++ "\n",
  )
}

let compare = async (baseline, precompiled) => {
  let first = await serveBuild(baseline)
  let second = try {
    await serveBuild(precompiled)
  } catch {
  | error =>
    first.server->closeServer
    throw(error)
  }
  try {
    await runSamples(
      {name: "baseline", build: first, samples: []},
      {name: "precompiled", build: second, samples: []},
    )
  } catch {
  | error =>
    second.server->closeServer
    first.server->closeServer
    throw(error)
  }
  second.server->closeServer
  first.server->closeServer
}

if main {
  let {positionals} = parseArgs({"allowPositionals": true})
  switch positionals {
  | [baseline, precompiled] => await compare(baseline, precompiled)
  | _ =>
    JsError.throwWithMessage("Usage: bun run measure:startup <baseline-dist> <precompiled-dist>")
  }
}
