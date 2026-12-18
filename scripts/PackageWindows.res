open ZodSchema
open WindowsArtifact

@val external main: bool = "import.meta.main"
@module("node:fs") external readText: (string, @as("utf8") _) => string = "readFileSync"
@module("fflate") external zip: (dict<bytes>, {"mtime": Date.t}) => bytes = "zipSync"

let manifestSchema: t<manifest> = strict({
  "revision": revisionSchema,
  "version": text()->optional,
  "actReferenceVersion": text()->minText(1),
  "files": array(
    strict({"path": text()->minText(1), "sha256": text()->matchText(/^[0-9a-f]{64}$/)}),
  ),
})

let checkedEntries = (directory, identity: identity) => {
  let path = join(directory, "manifest.json")
  if !exists(path) {
    JsError.throwWithMessage(
      "Missing Windows inputs. Run bun run build:windows with the same release options first.",
    )
  }
  let json = readText(path)
  let manifest = parse(manifestSchema, JSON.parseOrThrow(json))
  if manifest.revision != identity.revision || manifest.version != identity.version {
    JsError.throwWithMessage("Windows inputs belong to another revision or release.")
  }
  // Enumerate actual files instead of using paths supplied by the manifest.
  let files = Map.make()
  addFiles(files, directory, "")
  files->Map.delete("manifest.json")->ignore
  let entries = sortedFiles(files)
  if (
    !(files->Map.has("web/index.html")) ||
    !(files->Map.has("Rangbot.ActPlugin.dll")) ||
    fileHashes(entries) != manifest.files
  ) {
    JsError.throwWithMessage("Windows inputs are incomplete or changed since the build.")
  }
  entries->Array.push(("manifest.json", toBytes(json)))
  entries
}

let packageWindows = (identity, label) => {
  let entries = checkedEntries(inputDirectory(label), identity)
  publish(join(root, "artifacts/windows"), label, (_, result) => {
    let name = "rangbot-" ++ label ++ ".zip"
    // ZIP stores a local calendar date, with 1980 as its earliest year.
    let mtime = Date.makeWithYMD(~year=1980, ~month=0, ~day=1)
    let archive = zip(Dict.fromArray(entries), {"mtime": mtime})
    let checksum = sha256(archive) ++ "  " ++ name ++ "\n"
    write(join(result, name), archive)
    write(join(result, name ++ ".sha256"), checksum)
    stdout(checksum)
  })
}

if main {
  cli(packageWindows)
}
