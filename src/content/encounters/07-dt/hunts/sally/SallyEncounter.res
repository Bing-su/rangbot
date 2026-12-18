open EncounterDefinition

type safe = | @as("out") Out | @as("in") In | @as("cardinals") Cardinals
type state = {safe: array<safe>}
type castEvent = {abilityId: string}
type context = {state: state, event: castEvent}

let source = "Sally the Sweeper"
let models = matchAbility([("9636", Out), ("9637", In), ("9638", Cardinals)])
let initialState = () => {safe: []}

let safeName = safe =>
  switch safe {
  | Out => "out"
  | In => "in"
  | Cardinals => "cardinals"
  }

let collectModel = ({state, event}: context) =>
  switch models.get(event.abilityId) {
  // A fourth observation invalidates the sequence. More casts cannot repair it.
  | Some(safe) if state.safe->Array.length < 4 => {safe: state.safe->Array.concat([safe])}
  | _ => state
  }

let executeModels = ({state, event}: context): decision<state> => {
  let cleared = initialState()
  switch state.safe {
  | [start, middle, end] =>
    let reversed = event.abilityId == "963B" || event.abilityId == "963C"
    let first = safeName(reversed ? end : start)
    let second = safeName(middle)
    let third = safeName(reversed ? start : end)
    let alert = authoredAlert(
      "modelSequence",
      ~options={
        severity: Info,
        durationMs: 12000.0,
        values: dict{"first": first, "second": second, "third": third},
      },
    )
    {state: cleared, alerts: [alert]}
  | _ => {state: cleared, diagnostic: InsufficientEvidence}
  }
}

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-sally",
  ~zones=Zone("4A8"),
  ~initialState,
  [
    bindAbility({
      id: "collect-model",
      eventKind: StartsUsing,
      match: {abilityId: Many(models.keys), source},
      updateState: collectModel,
    }),
    bindAbility({
      id: "execute-models",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9639", "963A", "963B", "963C"]), source},
      postRun: executeModels,
    }),
  ],
)
