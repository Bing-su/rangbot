open ZodSchema

type url
type process
type hash
type entry
type bytes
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
@module("node:child_process")
external spawn: (string, array<string>, spawnOptions) => commandResult = "spawnSync"
@module("node:util") external parseArgs: 'options => args = "parseArgs"
@module("node:crypto") external hash: @as("sha256") _ => hash = "createHash"
@send external updateHash: (hash, bytes) => hash = "update"
@send external digest: (hash, @as("hex") _) => string = "digest"
@module("node:buffer") @scope("Buffer") external toBytes: string => bytes = "from"
@module("zod") @scope(("z", "iso")) external date: unit => t<string> = "date"
@val @scope("JSON") external pretty: ('data, @as(json`null`) _, @as(2) _) => string = "stringify"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val @scope(("process", "stderr")) external stderr: string => unit = "write"
@val external process: process = "process"
@set external exit: (process, int) => unit = "exitCode"
@val external displayError: exn => string = "String"
@val external moduleUrl: string = "import.meta.url"

let root = fileURLToPath(url("../", moduleUrl))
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
      let path = prefix == "" ? name : prefix ++ "/" ++ name
      files->Map.set(path, read(source))
    }
  })

@get external byteLength: bytes => int = "byteLength"
let nativeLoaders =
  ["win-x64", "win-x86", "win-arm64"]->Array.map(platform =>
    "runtimes/" ++ platform ++ "/native/WebView2Loader.dll"
  )

let requirePayload = files => {
  let required =
    [
      "Rangbot.ActPlugin.dll",
      "web/index.html",
      "LICENSE.md",
      "licenses/third-party-attributions.md",
      "licenses/webview2-LICENSE.txt",
      "licenses/webview2-NOTICE.txt",
    ]->Array.concat(nativeLoaders)
  required->Array.forEach(path => {
    if files->Map.get(path)->Option.mapOr(true, bytes => byteLength(bytes) == 0) {
      JsError.throwWithMessage("Windows inputs are incomplete: missing or empty " ++ path)
    }
  })
  // CI assembles the ZIP on Linux, but ACT reads it on a case-insensitive volume.
  let paths = Map.make()
  files->Map.forEachWithKey((_, path) => {
    let key = path->String.toLowerCase
    switch paths->Map.get(key) {
    | Some(other) =>
      JsError.throwWithMessage("Conflicting Windows paths: " ++ other ++ " and " ++ path)
    | None => paths->Map.set(key, path)
    }
  })
}

let sha256 = bytes => hash()->updateHash(bytes)->digest

let inputDirectory = label => join(join(root, "artifacts/windows-inputs"), label)
let fileHashes = entries => entries->Array.map(((path, bytes)) => {path, sha256: sha256(bytes)})
let sortedFiles = files => {
  let entries = files->Map.entries->Array.fromIterator
  entries->Array.sort(((left, _), (right, _)) => String.compare(left, right))
  entries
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

// Only publish complete directories. Never merge a new build into an older one.
let publish = (parent, label, prepare) => {
  let output = join(parent, label)
  if exists(output) {
    JsError.throwWithMessage("Output already exists: " ++ output)
  }
  mkdir(parent, ~options={"recursive": true})
  let staging = stagingPath(join(parent, ".staging-"))
  try {
    let result = join(staging, "result")
    mkdir(result)
    prepare(staging, result)
    rename(result, output)
  } catch {
  | error =>
    cleanup(staging)
    throw(error)
  }
  cleanup(staging)
  stdout(output ++ "\n")
}

let cli = execute =>
  try {
    let {values} = parseArgs({"options": {"release": {"type": "string", "multiple": true}}})
    let tag = switch values.release {
    | Some([tag]) => Some(tag)
    | Some(tags) if tags->Array.length > 1 =>
      JsError.throwWithMessage("Specify --release only once.")
    | _ => None
    }
    let identity = readIdentity(tag)
    execute(identity, identity.version->Option.getOr(identity.revision))
  } catch {
  | error =>
    stderr("Windows artifact failed: " ++ describe(error) ++ "\n")
    process->exit(1)
  }
