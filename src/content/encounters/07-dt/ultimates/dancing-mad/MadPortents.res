open EncounterDefinition
open! MadState
module Rules = MadRules

let arrows: matchTable<arrow> = matchEffects([
  ("130C", Up),
  ("130D", Down),
  ("130E", Right),
  ("130F", Left),
  ("13D7", Up),
  ("13D8", Down),
  ("13D9", Right),
  ("13DA", Left),
])
type position = {clockwise: (string, string), filipino: (string, string, string)}
// The first position is absolute. The second position is relative to the first.
let positions = dict{
  "up/up": {clockwise: ("W", "S"), filipino: ("SE", "N", "Outside")},
  "down/down": {clockwise: ("E", "N"), filipino: ("NW", "S", "Outside")},
  "right/right": {clockwise: ("N", "W"), filipino: ("SW", "E", "Outside")},
  "left/left": {clockwise: ("S", "E"), filipino: ("NE", "W", "Outside")},
  "down/left": {clockwise: ("ESE", "S"), filipino: ("WSW", "E", "")},
  "down/right": {clockwise: ("NE", "W"), filipino: ("SE", "S", "Inside")},
  "right/up": {clockwise: ("NW", "S"), filipino: ("NE", "E", "Inside")},
  "right/down": {clockwise: ("NNE", "E"), filipino: ("SSE", "N", "")},
  "left/up": {clockwise: ("SSW", "W"), filipino: ("NNW", "S", "")},
  "left/down": {clockwise: ("SE", "N"), filipino: ("SW", "W", "Inside")},
  "up/right": {clockwise: ("WNW", "N"), filipino: ("ENE", "W", "")},
  "up/left": {clockwise: ("SW", "E"), filipino: ("NW", "N", "Inside")},
}
let pairCallout = (first, second, strategy) => {
  let options = {...Rules.info, durationMs: 7000.0}
  let firstKey = arrowKey(first)
  let secondKey = arrowKey(second)
  switch (positions->Dict.get(firstKey ++ "/" ++ secondKey), strategy) {
  | (Some({clockwise: (start, next)}), "clockwise") =>
    authoredAlert("portentPlan", ~options={...options, values: dict{"start": start, "next": next}})
  | (Some({filipino: (start, next, zone)}), "filipino") =>
    authoredAlert(
      "portentPlan" ++ zone,
      ~options={...options, values: dict{"start": start, "next": next}},
    )
  | _ if first == second =>
    authoredAlert("portentSame", ~options={...options, values: dict{"first": firstKey}})
  | _ =>
    authoredAlert(
      "portentPair",
      ~options={...options, values: dict{"first": firstKey, "second": secondKey}},
    )
  }
}
let isLocalArrow = ({event} as context: context) =>
  arrows.get(event.effectId)->Option.isSome && MadPhase.inP1(context) && isYou(context)
let telePortentPair_postRun = ({event, context, state}: context): option<Rules.decision> => {
  let first = event.durationMs < 8000.0
  let previous = first ? state.portents.first : state.portents.second
  switch arrows.get(event.effectId) {
  | Some(arrow) if previous != Some(arrow) =>
    let portents = first ? {...state.portents, first: arrow} : {...state.portents, second: arrow}
    let next = {...state, portents}
    switch (portents.first, portents.second) {
    | (Some(first), Some(second)) =>
      Some({state: next, alerts: [pairCallout(first, second, context.options.teleportent)]})
    | _ => Some({state: next})
    }
  | _ => None
  }
}
let telePortentMoveAway_postRun = ({state}: context): Rules.decision => {
  let next = {...state, portents: {}}
  switch state.portents.first {
  | None => {state: next}
  | Some(_) => {
      state: next,
      alerts: [authoredAlert("portentMoveAway", ~options={durationMs: 3000.0})],
    }
  }
}

let rules = [
  Rules.observeEffect({
    id: "tele-portent-pair",
    eventKind: GainsEffect,
    condition: isLocalArrow,
    postRun: telePortentPair_postRun,
  }),
  Rules.observeEffect({
    id: "tele-portent-move-away",
    eventKind: LosesEffect,
    condition: isLocalArrow,
    postRun: telePortentMoveAway_postRun,
  }),
]
