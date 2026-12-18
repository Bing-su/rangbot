open ZodSchema

type url
type process
type hash
type entry
type bytes
type properties = {
  @as("PkgAdvancedCombatTracker") act: string,
  @as("PkgMicrosoft_Web_WebView2") webView: string,
}
type buildProperties = {@as("Properties") properties: properties}
type identity = {revision: string, version?: string, fileVersion?: string}
type args = {values: {release?: array<string>}}
type spawnOptions = {cwd: string, encoding: string, stdio: array<string>}
type commandResult = {
  stdout: Null.t<string>,
  status: Null.t<int>,
  signal: Null.t<string>,
  error?: JsError.t,
}
type entryHash = {path: string, sha256: string}
type manifest = {
  version?: string,
  revision: string,
  actReferenceVersion: string,
  files: array<entryHash>,
}

@new external url: (string, string) => url = "URL"
@module("node:url") external fileURLToPath: url => string = "fileURLToPath"
@module("node:path") external join: (string, string) => string = "join"
@module("node:path") external relative: (string, string) => string = "relative"
@module("node:path") external basename: string => string = "basename"
@module("node:path") external dirname: string => string = "dirname"
@module("node:path") external separator: string = "sep"
@module("node:fs") external exists: string => bool = "existsSync"
@module("node:fs") external mkdir: (string, ~options: {"recursive": bool}=?) => unit = "mkdirSync"
@module("node:fs") external stagingPath: string => string = "mkdtempSync"
@module("node:fs") external remove: (string, {"recursive": bool}) => unit = "rmSync"
@module("node:fs") external read: string => bytes = "readFileSync"
@module("node:fs") external write: (string, 'data) => unit = "writeFileSync"
@module("node:fs") external rename: (string, string) => unit = "renameSync"
@module("node:fs")
external children: (string, {"recursive": bool, "withFileTypes": bool}) => array<entry> =
  "readdirSync"
@get external entryName: entry => string = "name"
@get external parentPath: entry => string = "parentPath"
@send external isFile: entry => bool = "isFile"
@send external localeCompare: (string, string, @as("en") _) => int = "localeCompare"
@module("node:child_process")
external spawn: (string, array<string>, spawnOptions) => commandResult = "spawnSync"
@module("node:util") external parseArgs: 'options => args = "parseArgs"
@module("node:crypto") external hash: @as("sha256") _ => hash = "createHash"
@send external updateHash: (hash, bytes) => hash = "update"
@send external digest: (hash, @as("hex") _) => string = "digest"
@module("node:buffer") @scope("Buffer") external toBytes: string => bytes = "from"
@module("fflate") external zip: dict<bytes> => bytes = "zipSync"
@module("zod") @scope(("z", "iso")) external date: unit => t<string> = "date"
@val @scope("JSON") external pretty: ('data, @as(json`null`) _, @as(2) _) => string = "stringify"
@val @scope("Object") external fromEntries: array<(string, bytes)> => dict<bytes> = "fromEntries"
@val @scope("process") external bun: string = "execPath"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val @scope(("process", "stderr")) external stderr: string => unit = "write"
@val external process: process = "process"
@set external exit: (process, int) => unit = "exitCode"
@val external displayError: exn => string = "String"
@val external moduleUrl: string = "import.meta.url"
@val external main: bool = "import.meta.main"

let root = fileURLToPath(url("../", moduleUrl))
let actProject = "dotnet/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj"
let propertySchema: t<buildProperties> = object({
  "Properties": object({
    "PkgAdvancedCombatTracker": text()->minText(1),
    "PkgMicrosoft_Web_WebView2": text()->minText(1),
  }),
})
let revisionSchema = text()->matchText(/^(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})$/)
let releasePattern = /^v([0-9]{4})\.([0-9]{2})\.([0-9]{2})(?:\.([1-9][0-9]{0,4}))?$/

let run = (command, args, ~capture=false) => {
  let result = spawn(
    command,
    args,
    {
      cwd: root,
      encoding: "utf8",
      stdio: ["inherit", capture ? "pipe" : "inherit", "inherit"],
    },
  )
  result.error->Option.forEach(JsError.throw)
  let output = result.stdout->Null.toOption->Option.getOr("")
  if result.status != Null.make(0) {
    if capture && output != "" {
      stderr(output)
    }
    let status = switch result.signal->Null.toOption {
    | Some(signal) => signal
    | None => result.status->Null.toOption->Option.mapOr("null", value => Int.toString(value))
    }
    JsError.throwWithMessage(
      command ++ " " ++ args->Array.join(" ") ++ " failed (" ++ status ++ ").",
    )
  }
  capture ? output->String.trim : ""
}

let readRelease = tag => {
  let parts = releasePattern->RegExp.exec(tag)->Option.map(RegExp.Result.matches)
  let (year, month, day, hotfix) = switch parts {
  | Some([Some(year), Some(month), Some(day), hotfix]) => (year, month, day, hotfix)
  | _ => JsError.throwWithMessage("Invalid release tag " ++ tag ++ ": expected vYYYY.MM.DD[.N].")
  }
  let releaseDate = year ++ "-" ++ month ++ "-" ++ day
  if year == "0000" || safeParse(date(), releaseDate).data->Option.isNone {
    JsError.throwWithMessage("Invalid release date in " ++ tag ++ ".")
  }
  let revision = hotfix->Option.getOr("0")
  if revision->Int.fromString->Option.getOr(0) > 65535 {
    JsError.throwWithMessage(
      "Release revision in " ++ tag ++ " exceeds the Windows file version limit.",
    )
  }
  year ++ "." ++ month ++ "." ++ day ++ "." ++ revision
}

let readIdentity = (tag): identity => {
  let revision = parse(revisionSchema, run("git", ["rev-parse", "HEAD"], ~capture=true))
  switch tag {
  | None => {revision: revision}
  | Some(tag) =>
    let fileVersion = readRelease(tag)
    let commit = run(
      "git",
      ["rev-parse", "--verify", "refs/tags/" ++ tag ++ "^{commit}"],
      ~capture=true,
    )
    if commit != revision {
      JsError.throwWithMessage("Release tag " ++ tag ++ " must point to HEAD.")
    }
    if run("git", ["status", "--porcelain=v1", "--untracked-files=all"], ~capture=true) != "" {
      JsError.throwWithMessage("Release tag " ++ tag ++ " requires a clean checkout.")
    }
    {revision, version: tag->String.slice(~start=1), fileVersion}
  }
}

let addFiles = (files, directory, prefix) =>
  children(directory, {"recursive": true, "withFileTypes": true})->Array.forEach(entry => {
    if entry->isFile {
      let source = join(entry->parentPath, entry->entryName)
      let name = relative(directory, source)->String.split(separator)->Array.join("/")
      files->Map.set(prefix ++ "/" ++ name, read(source))
    }
  })

let readPayload = (build, webViewPackage) => {
  let files = Map.fromArray([
    ("Rangbot.ActPlugin.dll", read(join(build, "Rangbot.ActPlugin.dll"))),
    ("LICENSE.md", read(join(root, "LICENSE.md"))),
  ])
  // Keep the native SDK layout used by the plugin.
  ["win-x64", "win-x86", "win-arm64"]->Array.forEach(platform => {
    let name = "runtimes/" ++ platform ++ "/native/WebView2Loader.dll"
    files->Map.set(name, read(join(build, name)))
  })
  addFiles(files, join(build, "web"), "web")
  if !(files->Map.has("web/index.html")) {
    JsError.throwWithMessage("Missing web application.")
  }
  addFiles(files, join(root, "docs/licenses"), "licenses")
  ["LICENSE.txt", "NOTICE.txt"]->Array.forEach(name =>
    files->Map.set("licenses/webview2-" ++ name, read(join(webViewPackage, name)))
  )
  files
}

let sha256 = bytes => hash()->updateHash(bytes)->digest

let compilePayload = (staging, identity: identity) => {
  let web = join(staging, "web")
  let build = join(staging, "build")
  let informational = identity.version->Option.getOr("dev+" ++ identity.revision)
  let args = [
    "build",
    actProject,
    "--output",
    build,
    // A property query alone would only evaluate the project.
    "-target:Build",
    "-getProperty:PkgAdvancedCombatTracker,PkgMicrosoft_Web_WebView2",
    "-property:Configuration=Release",
    "-property:ArtifactsPath=" ++ join(staging, "dotnet"),
    "-property:RangbotWebRoot=" ++ web,
    "-property:InformationalVersion=" ++ informational,
    "-property:IncludeSourceRevisionInInformationalVersion=false",
  ]
  identity.fileVersion->Option.forEach(version =>
    args->Array.push("-property:FileVersion=" ++ version)
  )
  run(bun, ["run", "build", "--outDir", web])->ignore
  let metadata = run("dotnet", args, ~capture=true)
  let {properties} = parse(propertySchema, JSON.parseOrThrow(metadata))
  (readPayload(build, properties.webView), basename(properties.act))
}

let writeArchive = (staging, archivePath, identity: identity) => {
  let (payload, actReferenceVersion) = compilePayload(staging, identity)
  let entries = payload->Map.entries->Array.fromIterator
  entries->Array.sort(((left, _), (right, _)) => Int.compare(left->localeCompare(right), 0))
  let manifest: manifest = {
    version: ?identity.version,
    revision: identity.revision,
    actReferenceVersion,
    files: entries->Array.map(((path, bytes)) => {path, sha256: sha256(bytes)}),
  }
  entries->Array.push(("manifest.json", (pretty(manifest) ++ "\n")->toBytes))
  let archive = zip(fromEntries(entries))
  let checksum = sha256(archive) ++ "  " ++ basename(archivePath)
  mkdir(dirname(archivePath))
  write(archivePath, archive)
  write(archivePath ++ ".sha256", checksum ++ "\n")
  checksum
}

let describe = error =>
  switch error {
  | JsExn(raw) => raw->JsExn.message->Option.getOr(displayError(error))
  | _ => displayError(error)
  }

let cleanup = staging =>
  try {
    remove(staging, {"recursive": true})
  } catch {
  | error =>
    stderr("Could not remove package staging at " ++ staging ++ ": " ++ describe(error) ++ "\n")
  }

let packageWindows = tag => {
  let identity = readIdentity(tag)
  let label = identity.version->Option.getOr(identity.revision)
  let archive = "rangbot-" ++ label ++ ".zip"
  let outputRoot = join(root, "artifacts/windows")
  let output = join(outputRoot, label)
  if exists(output) {
    JsError.throwWithMessage("Output already exists: " ++ output)
  }
  mkdir(outputRoot, ~options={"recursive": true})
  let staging = stagingPath(join(outputRoot, ".package-"))
  try {
    let result = join(staging, "result")
    let checksum = writeArchive(staging, join(result, archive), identity)
    rename(result, output)
    stdout(checksum ++ "\n" ++ join(output, archive) ++ "\n")
  } catch {
  | error =>
    cleanup(staging)
    throw(error)
  }
  cleanup(staging)
}

let cli = () =>
  try {
    let {values} = parseArgs({"options": {"release": {"type": "string", "multiple": true}}})
    let tag = switch values.release {
    | Some([tag]) => Some(tag)
    | Some(tags) if tags->Array.length > 1 =>
      JsError.throwWithMessage("Specify --release only once.")
    | _ => None
    }
    packageWindows(tag)
  } catch {
  | error =>
    stderr("Windows package failed: " ++ describe(error) ++ "\n")
    process->exit(1)
  }

if main {
  cli()
}
