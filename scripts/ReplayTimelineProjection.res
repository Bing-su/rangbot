type arguments = {positionals: array<string>}
type hash
type report = {
  @as("timeline_sha256") timelineHash: string,
  @as("input_sha256") inputHash: string,
  observations: int,
  events: array<TimelineRecording.event>,
  phases: array<TimelineRecording.phase>,
  diagnostics: array<TimelineRecording.diagnostic>,
  @as("not_checked") unchecked: array<string>,
}
@module("node:util") external parseArgs: {"allowPositionals": bool} => arguments = "parseArgs"
@module("node:fs/promises")
external read: (string, @as("utf8") _) => promise<string> = "readFile"
@module("node:fs/promises")
external write: (string, string, {"flag": string}) => promise<unit> = "writeFile"
@module("node:crypto") external sha256: @as("sha256") _ => hash = "createHash"
@send external update: (hash, string) => hash = "update"
@send external finish: (hash, @as("hex") _) => string = "digest"
@val @scope("JSON") external json: 'value => string = "stringify"
@val @scope("JSON") external pretty: ('value, @as(json`null`) _, @as(2) _) => string = "stringify"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val external main: bool = "import.meta.main"

let run = async () => {
  let {positionals} = parseArgs({"allowPositionals": true})
  let (sourceFile, inputFile, outputFile) = switch positionals {
  | [source, projection, report] => (source, projection, report)
  | _ =>
    JsError.throwWithMessage(
      "Usage: bun run replay:timeline-projection <timeline.kdl> <projection.json> <report.json>",
    )
  }
  let (source, jsonInput) = await Promise.all2((read(sourceFile), read(inputFile)))
  let envelope = ZodSchema.parse(TimelineRecordingCodec.projection, JSON.parseOrThrow(jsonInput))
  let timelineHash = sha256()->update(source)->finish
  if timelineHash != envelope.timelineHash {
    JsError.throwWithMessage("Projection was prepared for a different timeline")
  }
  let document = TimelineDocument.read(Text(source))
  let result = TimelineRecording.replayRecording(
    document,
    envelope.recording,
    envelope.recording.endMs,
  )
  let report: report = {
    timelineHash,
    inputHash: envelope.inputHash,
    observations: envelope.recording.observations->Array.length,
    events: result.events,
    phases: result.phases,
    diagnostics: result.diagnostics,
    unchecked: envelope.unchecked,
  }
  await write(outputFile, pretty(report) ++ "\n", {"flag": "wx"})
  stdout(
    json({
      "report": outputFile,
      "observations": report.observations,
      "events": report.events->Array.length,
    }) ++ "\n",
  )
}

if main {
  await run()
}
