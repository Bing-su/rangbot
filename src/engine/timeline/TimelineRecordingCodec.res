open ZodSchema

type input

type observation = {
  @as("at_ms") atMs: float,
  @as("type") kind: string,
  fields: dict<string>,
  @as("source_event_index") sourceEventIndex?: float,
}
type recording = {
  version: int,
  @as("end_ms") endMs: float,
  observations: array<observation>,
}

type context
@unboxed type pathElement = Key(string) | Index(int)
type issue = {code: string, path: array<pathElement>, message: string}
@send
external refineRecording: (t<recording>, (recording, context) => unit) => t<recording> =
  "superRefine"
@send external addIssue: (context, issue) => unit = "addIssue"

let time = finiteNumber()->integral->nonnegativeFloat->maxFloat(10000000000000.0)
let observationSchema: t<observation> = strict({
  "at_ms": time,
  "type": text()->minText(1),
  "fields": record(text(), text()),
  "source_event_index": finiteNumber()->integral->nonnegativeFloat->optional,
})

let validateTimes = (input: recording, context) => {
  let previous = ref(0.0)
  input.observations->Array.forEachWithIndex((observation, index) => {
    if observation.atMs < previous.contents || observation.atMs > input.endMs {
      context->addIssue({
        code: "custom",
        path: [Key("observations"), Index(index), Key("at_ms")],
        message: "Observations must remain ordered within the recording",
      })
    }
    previous := observation.atMs
  })
}

let recordingSchema: t<recording> = strict({
  "version": literal(1),
  "end_ms": time,
  "observations": array(observationSchema),
})->refineRecording(validateTimes)

let parseInput = (input: input) => parse(recordingSchema, input)

type browserProjection = {
  @as("timeline_sha256") timelineHash: string,
  recording: recording,
}
type projection = {
  @as("timeline_sha256") timelineHash: string,
  @as("input_sha256") inputHash: string,
  recording: recording,
  @as("not_checked") unchecked: array<string>,
}
let sha256 = text()->matchText(/^[0-9a-f]{64}$/)
let projectionFields = {
  "version": literal(1),
  "timeline_sha256": sha256,
  "recording": recordingSchema,
}
let browserProjection: t<browserProjection> = object(projectionFields)
let projection: t<projection> = browserProjection->extend({
  "input_sha256": sha256,
  "not_checked": array(text()),
})
