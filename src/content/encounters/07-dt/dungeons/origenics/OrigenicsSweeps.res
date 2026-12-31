open EncounterDefinition

type side = | @as("left") Left | @as("right") Right | @as("frontOrSides") FrontOrSides
type t = array<side>
let empty = (): t => []
let directions: matchTable<side> = matchAbility([
  ("8E71", (Left: side)),
  ("8E72", Right),
  ("8E73", FrontOrSides),
])
let ids = directions.keys
let direction = directions.require
let key = (side: side) => (side :> string)

let first = side =>
  switch side {
  | FrontOrSides => authoredAlert("frontOrSides", ~options={durationMs: 7000.0})
  | Left | Right =>
    authoredAlert("sideAvoidFront", ~options={durationMs: 7000.0, values: dict{"side": key(side)}})
  }

let collect = (seen: t, side) => {
  if seen->Array.includes(side) {
    None
  } else {
    let next = seen->Array.concat([side])
    let alerts = switch next {
    | [first, second, third] =>
      let values = dict{"first": key(first), "second": key(second), "third": key(third)}
      [authoredAlert("sweepSequence", ~options={...info, durationMs: 8000.0, values})]
    | _ => []
    }
    Some((next, alerts))
  }
}

let followup = (seen: t) => {
  let warn = message => authoredAlert(message, ~options={durationMs: 4500.0})
  switch seen {
  | [_, FrontOrSides, side] | [_, side, FrontOrSides] =>
    authoredAlert("sideAvoidRear", ~options={durationMs: 4500.0, values: dict{"side": key(side)}})
  | [_, Left, Right] => warn("leftRightAvoidRear")
  | [_, Right, Left] => warn("rightLeftAvoidRear")
  | _ => warn("watchRemainingSweeps")
  }
}
