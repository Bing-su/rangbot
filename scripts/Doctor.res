open ZodSchema

@module("node:fs") external read: (string, @as("utf8") _) => string = "readFileSync"
@module("node:child_process")
external version: (string, array<string>, {"encoding": string}) => string = "execFileSync"
@val @scope(("Bun", "semver")) external satisfies: (string, string) => bool = "satisfies"
@val @scope("Bun") external bunVersion: string = "version"
@val external main: bool = "import.meta.main"

type project = {packageManager: string}
type vite = {engines: {node: string}}
let projectSchema: t<project> = object({"packageManager": text()->matchText(/^bun@.+$/)})
let viteSchema: t<vite> = object({"engines": object({"node": text()->minText(1)})})

let requireVersion = (name, installed, required) => {
  Console.log(name ++ " " ++ installed)
  if !satisfies(installed, required) {
    JsError.throwWithMessage(name ++ " requires " ++ required)
  }
}

if main {
  let project = parse(projectSchema, JSON.parseOrThrow(read("package.json")))
  let vite = parse(viteSchema, JSON.parseOrThrow(read("node_modules/vite-plus/package.json")))
  let installed = command => version(command, ["--version"], {"encoding": "utf8"})->String.trim
  requireVersion("Bun", bunVersion, project.packageManager->String.slice(~start=4))
  requireVersion("Node.js", installed("node")->String.replaceRegExp(/^v/, ""), vite.engines.node)
  // The SDK resolver applies global.json in the working directory.
  Console.log(".NET SDK " ++ installed("dotnet"))
}
