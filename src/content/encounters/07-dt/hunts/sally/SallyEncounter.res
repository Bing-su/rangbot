open EncounterDefinition

type safe = | @as("out") Out | @as("in") In | @as("cardinals") Cardinals
type order = Forward | Reverse

let boss = enemy("Sally the Sweeper")
let models = Observation.sequence(
  boss,
  [("9636", Out), ("9637", In), ("9638", Cardinals)],
  ~limit=3,
)
let finishers = Observation.latestCast(
  boss,
  [("9639", Forward), ("963A", Forward), ("963B", Reverse), ("963C", Reverse)],
)
let safeName = (safe: safe) => (safe :> string)

let executeModels = ((order, steps)) =>
  switch steps {
  | [start, second, end] =>
    let (first, third) = switch order {
    | Forward => (start, end)
    | Reverse => (end, start)
    }
    let values = dict{
      "first": safeName(first),
      "second": safeName(second),
      "third": safeName(third),
    }
    Observation.show("modelSequence", ~options={...info, durationMs: 12000.0, values})
  | _ => MissingEvidence
  }

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-sally",
  ~zones=Zone("4A8"),
  [Observation.on(finishers).withLatest(models).consume("execute-models", executeModels)],
)
