type writeOptions = {check?: bool, force?: bool}
type mkdirOptions = {recursive: bool}
type entry = {name: string, source: string, destination: string, existing: option<string>}

@module("node:path") external resolve: string => string = "resolve"
@module("node:path") external child: (string, string) => string = "resolve"
@module("node:path") external relative: (string, string) => string = "relative"
@module("node:path") external isAbsolute: string => bool = "isAbsolute"
@module("node:path") external separator: string = "sep"
@module("node:fs/promises") external mkdir: (string, mkdirOptions) => promise<unit> = "mkdir"
@module("node:fs/promises")
external readFile: (string, @as("utf8") _) => promise<string> = "readFile"
@module("node:fs/promises")
external writeFile: (string, string, @as("utf8") _) => promise<unit> = "writeFile"
@get external errorCode: JsExn.t => option<string> = "code"

let containedPath = (directory, name) => {
  let destination = child(directory, name)
  let within = relative(resolve(directory), destination)

  // A leading '..' in a filename is valid; a parent segment crosses the directory boundary.
  if (
    within == "" ||
    within == ".." ||
    within->String.startsWith(".." ++ separator) ||
    isAbsolute(within)
  ) {
    JsError.throwWithMessage("Path must stay within " ++ directory ++ ": " ++ name)
  }
  destination
}

let readOptional = async file => {
  try Some(await readFile(file)) catch {
  | JsExn(error) if errorCode(error) == Some("ENOENT") => None
  | error => StaticSource.rethrow(error)
  }
}

let writeGenerated = async (directory, files, ~options=?) => {
  let check = options->Option.flatMap((options: writeOptions) => options.check) == Some(true)
  let force = options->Option.flatMap((options: writeOptions) => options.force) == Some(true)
  let entries = await files
  ->Dict.toArray
  ->Array.map(async ((name, source)): entry => {
    let destination = containedPath(directory, name)
    {name, source, destination, existing: await readOptional(destination)}
  })
  ->Promise.all
  let changed = entries->Array.filter(entry => entry.existing != Some(entry.source))
  // Preflight the whole draft before changing any output file.
  changed->Array.forEach(entry => {
    if check {
      JsError.throwWithMessage("Generated file is missing or stale: " ++ entry.name)
    }
    if Option.isSome(entry.existing) && !force {
      JsError.throwWithMessage(
        "Output already exists: " ++ entry.name ++ "; use a new directory or --force to replace it",
      )
    }
  })
  if !check {
    await mkdir(directory, {recursive: true})
    let _ = await changed
    ->Array.map(entry => writeFile(entry.destination, entry.source))
    ->Promise.all
  }
}
