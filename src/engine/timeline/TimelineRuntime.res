type schema<'value>
type bindingInputs = array<unknown>
type creation = {trace?: bool}

@module("zod") @scope("z") external number: unit => schema<float> = "number"
@module("zod") @scope("z") external string: unit => schema<string> = "string"
@module("zod") @scope("z") external array: schema<'value> => schema<array<'value>> = "array"
@module("zod") @scope("z")
external record: (schema<string>, schema<'value>) => schema<dict<'value>> = "record"
@module("zod") @scope("z") external strict: 'fields => schema<'value> = "strictObject"
@module("zod") @scope("z") external literal: string => schema<string> = "literal"
@module("zod") @scope("z") external enumeration: array<string> => schema<string> = "enum"
@module("zod") @scope("z")
external discriminated: (string, array<schema<'value>>) => schema<'value> = "discriminatedUnion"
@send external parse: (schema<'value>, 'input) => 'value = "parse"
@send external finite: schema<float> => schema<float> = "finite"
@send external integer: schema<float> => schema<float> = "int"
@send external nonnegative: schema<float> => schema<float> = "nonnegative"
@send external max: (schema<float>, float) => schema<float> = "max"
@send external nonempty: schema<string> => schema<string> = "nonempty"
@send external optional: schema<'value> => schema<option<'value>> = "optional"
@val @scope("Number") external safeMaximum: float = "MAX_SAFE_INTEGER"

let time = number()->finite->nonnegative->max(safeMaximum)
let sequence = number()->integer->nonnegative->optional
let observation: schema<TimelineSignal.observation> = strict({
  "fields": record(string()->nonempty, string()),
  "kind": string()->nonempty,
})
let input: schema<TimelineExecution.input> = discriminated(
  "kind",
  [
    strict({
      "atMs": time,
      "sequence": sequence,
      "kind": literal("advance"),
      "signals": array(observation),
    }),
    strict({
      "atMs": time,
      "sequence": sequence,
      "kind": enumeration(["reset", "sourceLost"]),
    }),
  ],
)
let limits: schema<TimelineUpcoming.options> = strict({
  "horizonMs": time,
  "maxRows": number()->integer->nonnegative->max(safeMaximum),
})

let project = (frame, options: TimelineUpcoming.options) =>
  TimelineUpcoming.project(frame, parse(limits, options))
let upcoming = (frame, maxRows) => project(frame, {horizonMs: 3_600_000.0, maxRows}).rows
let create = (document, bindings, options: option<creation>) =>
  TimelineExecution.create(
    document,
    TimelinePlan.readBindings(document, bindings->Option.getOr([])),
    options->Option.flatMap(options => options.trace) == Some(true),
  )
let step = (previous, observation, options) =>
  TimelineExecution.step(
    previous,
    parse(input, observation),
    options->Option.getOr(({}: TimelineExecution.stepOptions)),
  )

type api = {
  create: (TimelinePlan.timeline, option<bindingInputs>, option<creation>) => TimelineState.frame,
  step: (
    TimelineState.frame,
    unknown,
    option<TimelineExecution.stepOptions>,
  ) => TimelineState.frame,
  upcoming: (TimelineState.frame, float) => array<TimelineState.upcomingRow>,
  project: (TimelineState.frame, TimelineUpcoming.options) => TimelineUpcoming.forecast,
}
let timelineRuntime: api = {create, step, upcoming, project}
