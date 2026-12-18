open EncounterDefinition

type direction = | @as("L") Left | @as("R") Right
type state = {safe: array<direction>}
type context = {state: state}

let source = "Rrax Yity'a"
let cast = castFrom(source)
let initialState = () => {safe: []}
let directionCode = (direction: direction) =>
  switch direction {
  | Left => "L"
  | Right => "R"
  }

let collect = (key, direction, abilityId) =>
  bindAbility({
    id: key,
    eventKind: StartsUsing,
    match: {abilityId, source},
    updateState: ({state}: context) => {safe: HuntCasts.collectTriple(state.safe, direction)},
    alert: authoredAlert(key),
  })

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-rrax",
  ~zones=Zone("4A5"),
  ~initialState,
  [
    cast("laughing-leap", One("91FC"), callout("awayFromFront")),
    collect("left", Left, Many(["912C", "912E"])),
    collect("right", Right, Many(["912D", "912F"])),
    bindAbility({
      id: "sequence",
      eventKind: StartsUsing,
      match: {abilityId: One("9132"), source},
      postRun: ({state}: context) => {
        // An incomplete observation cannot identify a full sequence.
        let complete = state.safe->Array.length == 3
        let key = complete
          ? "sequence" ++ state.safe->Array.map(directionCode)->Array.join("")
          : "unknown"
        {
          state: initialState(),
          alerts: [authoredAlert(key, ~options={durationMs: 11500.0})],
          diagnostic: ?(complete ? None : Some(InsufficientEvidence)),
        }
      },
    }),
  ],
)
