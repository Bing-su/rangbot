module Files = ImporterFiles
module Inspect = CactbotInspect

type versions = {bun?: string}
type process
type launchEnvironment = {@as("PATH") path: string}
type inherited = {@as("PATH") path: string}
type spawnOptions = {env: dict<string>, stdio: string}
type spawnResult = {error?: unknown, status: Null.t<int>}
type fileIdentity = {dev: bigint, ino: bigint}
type identityOptions = {bigint: bool, throwIfNoEntry?: bool}
type cause = {cause: unknown}
type args = {values: unknown, positionals: array<string>}
type options = {
  source: string,
  out: string,
  encounter?: string,
  outputs: string,
  title?: string,
  start?: string,
  wipe?: string,
  check: bool,
  force: bool,
}
type command = | @as("inspect") Inspect | @as("resources") Resources | @as("timeline") Timeline
type formattingIssue = {message: string}
type formatted = {errors: array<formattingIssue>, code: string}
type inventory = {encounters: dict<CactbotReport.encounter>, timelineAvailable: bool}

@val external process: process = "process"
@val @scope("process") external versions: versions = "versions"
@val @scope("process") external execPath: string = "execPath"
@val @scope("process") external argv: array<string> = "argv"
@val @scope("process") external platform: string = "platform"
@val @scope("process") external env: dict<string> = "env"
@val @scope("process") external exit: int => 'value = "exit"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val @scope(("process", "stderr")) external stderr: string => unit = "write"
@set external setExitCode: (process, int) => unit = "exitCode"
@val @scope("Bun") external which: (string, launchEnvironment) => Null.t<string> = "which"
@val external moduleUrl: string = "import.meta.url"
@module("node:url") external fileURLToPath: string => string = "fileURLToPath"
@module("node:fs") external stat: (string, identityOptions) => option<fileIdentity> = "statSync"
@module("node:child_process")
external spawn: (string, array<string>, spawnOptions) => spawnResult = "spawnSync"
@module("node:path") external delimiter: string = "delimiter"
@module("node:path") external pathResolve: string => string = "resolve"
@module("node:path") external extension: string => string = "extname"
@module("node:path") external basename: string => string = "basename"
@module("node:util") external parseArgs: 'config => args = "parseArgs"
@module("smol-toml") external stringify: 'value => string = "stringify"
@module("vite-plus/fmt") external format: (string, string) => promise<formatted> = "format"
@new external launchError: (string, cause) => JsError.t = "Error"
@val @scope("Object")
external mergeEnvironment: (dict<string>, dict<string>, inherited) => dict<string> = "assign"

let launchNode = () => {
  // TypeScript's sync transport requires Node even when Bun places its link on PATH.
  let bun = stat(execPath, {bigint: true})->Option.getOrThrow
  let executable = platform == "win32" ? "node.exe" : "node"
  let directories = env->Dict.get("PATH")->Option.getOr("")->String.split(delimiter)
  let search = []
  let rec find = index =>
    switch directories->Array.get(index) {
    | None => JsError.throwWithMessage("The cactbot importer requires a Node.js executable on PATH")
    | Some(directory) =>
      let node = which(executable, {path: directory == "" ? "." : directory})->Null.toOption
      let candidate =
        node->Option.flatMap(node => stat(node, {bigint: true, throwIfNoEntry: false}))
      switch (node, candidate) {
      | (_, Some(candidate)) if candidate.dev == bun.dev && candidate.ino == bun.ino =>
        find(index + 1)
      | (Some(node), Some(_)) =>
        search->Array.push(directory)
        let path =
          search->Array.concat(directories->Array.slice(~start=index + 1))->Array.join(delimiter)
        let args =
          ["--import", "vite-plus/register", fileURLToPath(moduleUrl)]->Array.concat(
            argv->Array.slice(~start=2),
          )
        let result = spawn(
          node,
          args,
          {env: mergeEnvironment(Dict.make(), env, {path: path}), stdio: "inherit"},
        )
        switch result.error {
        | Some(cause) =>
          JsError.throw(
            launchError("Could not run the cactbot importer with Node.js", {cause: cause}),
          )
        | None => exit(result.status->Null.toOption->Option.getOr(1))
        }
      | _ =>
        search->Array.push(directory)
        find(index + 1)
      }
    }
  find(0)
}

@send external trim: ZodSchema.t<string> => ZodSchema.t<string> = "trim"

let configuration = {
  open ZodSchema
  let nonempty = text()->trim->minText(1)
  let command = enumeration([Inspect, Resources, Timeline])
  let options: t<options> = object({
    "source": nonempty,
    "out": nonempty,
    "encounter": nonempty->optional,
    "outputs": nonempty->default("resources/outputs.ts"),
    "title": nonempty->optional,
    "start": nonempty->optional,
    "wipe": nonempty->optional,
    "check": boolean(),
    "force": boolean(),
  })
  (command, options)
}
let arguments = () => {
  let string = {"type": "string"}
  let flag = {"type": "boolean", "default": false}
  let {values, positionals} = parseArgs({
    "allowPositionals": true,
    "options": {
      "source": string,
      "out": string,
      "encounter": string,
      "outputs": string,
      "title": string,
      "start": string,
      "wipe": string,
      "check": flag,
      "force": flag,
    },
  })
  let (command, options) = configuration
  let command = ZodSchema.parse(command, positionals->Array.get(0))
  let options = ZodSchema.parse(options, values)
  if positionals->Array.length != 1 || (command != Resources && Option.isNone(options.encounter)) {
    JsError.throwWithMessage(
      "Usage: bun run import:cactbot <inspect|timeline> --source <directory> --encounter <relative-path> --out <directory> [--title <name>] [--start <event-id>] [--wipe <event-id>] [--check] [--force]; resources uses [--outputs <relative-file>] instead of --encounter",
    )
  }
  (command, options)
}

let readSource = async (directory, name): StaticSource.source => {
  let source = await Files.readFile(Files.containedPath(directory, name))
  {path: name, source}
}

let extractResources = async (options, directory, writeOptions) => {
  let extracted = Inspect.extractResources(await readSource(directory, options.outputs))
  await Files.writeGenerated(
    options.out,
    dict{
      "en.toml": TriggerMessages.resourceCatalog(extracted.messages, English),
      "ko.toml": TriggerMessages.resourceCatalog(extracted.messages, Korean),
      "messages.toml": stringify(extracted),
    },
    ~options=writeOptions,
  )
  stdout(
    Int.toString(extracted.messages->Array.length) ++
    " message drafts; " ++
    Int.toString(
      extracted.diagnostics->Array.length,
    ) ++ " review items. No upstream code executed.\n",
  )
}

let sourceTitle = fields =>
  switch fields->Array.find(field => Inspect.info(field).name == "id") {
  | Some(Inspect.Literal({value: StaticSource.Text(title)})) => Some(title)
  | _ => None
  }
let buildDraft = (timeline, triggerFile, options, base) => {
  let {fields} = Inspect.inspectTriggers(triggerFile)
  let title = options.title->Option.orElse(sourceTitle(fields))->Option.getOr(basename(base))
  let {?start, ?wipe} = options
  let lowering: TimelineLowering.options = {title, ?start, ?wipe}
  let draft = TimelineDraft.timelineDraft(timeline, fields, lowering)
  if !draft.complete {
    stderr(
      "Timeline needs manual authoring; see conversion.toml. No new KDL was written; any existing KDL is unchanged.\n",
    )
    setExitCode(process, 1)
  }
  draft.files
}

let inspectDraft = async (
  base,
  triggerFile,
  timeline,
  timelineAvailable,
  extracted: TriggerMessages.extraction,
) => {
  let encounter = CactbotReport.inspectEncounter(triggerFile, timeline)
  let encounters = Dict.fromArray([(base, encounter)])
  let report = await format("report.md", CactbotReport.renderReport(encounters, extracted.messages))
  switch report.errors->Array.get(0) {
  | Some(error) => JsError.throwWithMessage("Could not format import report: " ++ error.message)
  | None =>
    let inventory: inventory = {encounters, timelineAvailable}
    dict{"inventory.toml": stringify(inventory), "report.md": report.code}
  }
}

let extractEncounter = async (command, options, directory, writeOptions) => {
  let selected = options.encounter->Option.getOr("")
  let suffix = extension(selected)
  let base =
    suffix == ".ts" || suffix == ".txt"
      ? selected->String.slice(~start=0, ~end=-(suffix->String.length))
      : selected
  let triggerSource = await readSource(directory, base ++ ".ts")
  let timelinePath = base ++ ".txt"
  let timelineText = if command == Timeline {
    Some((await readSource(directory, timelinePath)).source)
  } else {
    await Files.readOptional(Files.containedPath(directory, timelinePath))
  }
  let timeline: StaticSource.source = {path: timelinePath, source: timelineText->Option.getOr("")}
  let triggerFile = StaticSource.parseSource(triggerSource)
  let extracted = TriggerMessages.extractTriggerMessages(triggerFile)
  let drafts = if command == Inspect {
    await inspectDraft(base, triggerFile, timeline, Option.isSome(timelineText), extracted)
  } else {
    buildDraft(timeline, triggerFile, options, base)
  }
  let artifacts = Dict.fromArray([("messages.toml", stringify(extracted)), ...drafts->Dict.toArray])
  await Files.writeGenerated(options.out, artifacts, ~options=writeOptions)
  stdout(
    (options.check ? "Checked" : "Wrote") ++
    " drafts for " ++
    base ++
    "; " ++
    Int.toString(extracted.diagnostics->Array.length) ++ " message review items.\n",
  )
}

if Option.isSome(versions.bun) {
  launchNode()
}

let (command, options) = arguments()
let directory = pathResolve(options.source)
let writeOptions: Files.writeOptions = {check: options.check, force: options.force}

await (
  command == Resources
    ? extractResources(options, directory, writeOptions)
    : extractEncounter(command, options, directory, writeOptions)
)
