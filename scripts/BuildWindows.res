open ZodSchema
open WindowsArtifact

@val external main: bool = "import.meta.main"
@val @scope("process") external bun: string = "execPath"

type properties = {
  @as("PkgAdvancedCombatTracker") act: string,
  @as("PkgMicrosoft_Web_WebView2") webView: string,
}
type buildProperties = {@as("Properties") properties: properties}
let actProject = "dotnet/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj"
let propertySchema: t<buildProperties> = object({
  "Properties": object({
    "PkgAdvancedCombatTracker": text()->minText(1),
    "PkgMicrosoft_Web_WebView2": text()->minText(1),
  }),
})
let readPayload = (build, web, webViewPackage) => {
  let files = Map.fromArray([
    ("Rangbot.ActPlugin.dll", read(join(build, "Rangbot.ActPlugin.dll"))),
    ("LICENSE.md", read(join(root, "LICENSE.md"))),
  ])
  // Keep the native SDK layout used by the plugin.
  ["win-x64", "win-x86", "win-arm64"]->Array.forEach(platform => {
    let name = "runtimes/" ++ platform ++ "/native/WebView2Loader.dll"
    files->Map.set(name, read(join(build, name)))
  })
  addFiles(files, web, "web")
  if !(files->Map.has("web/index.html")) {
    JsError.throwWithMessage("Missing web application.")
  }
  addFiles(files, join(root, "docs/licenses"), "licenses")
  ["LICENSE.txt", "NOTICE.txt"]->Array.forEach(name =>
    files->Map.set("licenses/webview2-" ++ name, read(join(webViewPackage, name)))
  )
  files
}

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
    "-property:InformationalVersion=" ++ informational,
    "-property:IncludeSourceRevisionInInformationalVersion=false",
  ]
  identity.fileVersion->Option.forEach(version =>
    args->Array.push("-property:FileVersion=" ++ version)
  )
  run(bun, ["run", "vp", "build", "--outDir", web])->ignore
  let metadata = run("dotnet", args, ~capture=true)
  let {properties} = parse(propertySchema, JSON.parseOrThrow(metadata))
  (readPayload(build, web, properties.webView), basename(properties.act))
}

let buildWindows = (identity, label) =>
  publish(dirname(inputDirectory(label)), label, (staging, result) => {
    let (payload, actReferenceVersion) = compilePayload(staging, identity)
    let entries = sortedFiles(payload)
    let manifest: manifest = {
      version: ?identity.version,
      revision: identity.revision,
      actReferenceVersion,
      files: fileHashes(entries),
    }
    entries->Array.forEach(((name, bytes)) => {
      let path = join(result, name)
      mkdir(dirname(path), ~options={"recursive": true})
      write(path, bytes)
    })
    write(join(result, "manifest.json"), pretty(manifest) ++ "\n")
  })

if main {
  cli(buildWindows)
}
