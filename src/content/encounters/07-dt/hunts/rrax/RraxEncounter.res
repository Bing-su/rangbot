open EncounterDefinition

type direction = | @as("L") Left | @as("R") Right
type state = {safe: array<direction>}
type context = {state: state}

let boss = enemy("Rrax Yity'a")
let initialState = () => {safe: []}
let directionCode = (direction: direction) => (direction :> string)

let finish = ({state}: context): decision<state> => {
  let complete = state.safe->Array.length == 3
  let key = complete
    ? "sequence" ++ state.safe->Array.map(directionCode)->Array.join("")
    : "unknown"
  let diagnostic = complete ? None : Some(InsufficientEvidence)
  announce(key, ~state=initialState(), ~options={durationMs: 11500.0}, ~diagnostic?)
}

let collect = (key, direction, ids) =>
  boss.cast(key, ids, callout(key), ~updateState=({state}: context) => {
    safe: HuntCasts.collectTriple(state.safe, direction),
  })

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-rrax",
  ~zones=Zone("4A5"),
  ~initialState,
  [
    boss.cast("laughing-leap", ["91FC"], callout("awayFromFront")),
    collect("left", Left, ["912C", "912E"]),
    collect("right", Right, ["912D", "912F"]),
    boss.decideCast("sequence", ["9132"], finish),
  ],
)
