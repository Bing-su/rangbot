open ZodSchema
type bindingInputs = array<unknown>
type creation = {trace?: bool}

@val @scope("Number") external safeMaximum: float = "MAX_SAFE_INTEGER"

let time = finiteNumber()->nonnegativeFloat->maxFloat(safeMaximum)
let sequence = finiteNumber()->integral->nonnegativeFloat->optional
let observation: t<TimelineSignal.observation> = strict({
  "fields": record(text()->minText(1), text()),
  "kind": text()->minText(1),
})
let input: t<TimelineExecution.input> = discriminated(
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
let limits: t<TimelineUpcoming.options> = strict({
  "horizonMs": time,
  "maxRows": finiteNumber()->integral->nonnegativeFloat->maxFloat(safeMaximum),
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
