open EncounterDefinition
module Fight = P12sState
type state = Fight.state
type context = Fight.context

let athena = Fight.athena
// Only lower openings can calibrate the door boss's first marker.
type wingStart = Below(int) | Above
let openings = [
  ("82E7", ("left", Below(0x01aa))),
  ("82E8", ("right", Below(0x01a9))),
  ("82E1", ("left", Above)),
  ("82E2", ("right", Above)),
]
let opening = matchAbility(openings)
let calibration = matchAbility(
  openings->Array.filterMap(entry =>
    switch entry {
    | (id, (_, Below(marker))) => Some((id, marker))
    | (_, (_, Above)) => None
    }
  ),
)
let firstCasts = opening.keys
let middleCasts = ["82E3", "82E4", "82E9", "82EA"]
let finalCasts = ["82E5", "82E6", "82EB", "82EC"]
let safeSide = leftAttack => leftAttack ? "right" : "left"
let movement = (previous: string, next, topDown) => (previous == next) == topDown ? "stay" : "swap"
let travel = (twoA: Fight.twoA) => twoA.first == twoA.second ? "back" : "through"

let collectWing = (wing: Fight.wing, mark) => {
  let secondMark = mark == Some(Int.toFloat(0x01a7)) || mark == Some(Int.toFloat(0x01a8))
  let thirdMarks = [0x01af, 0x01b0, 0x01b1, 0x01b2]
  let thirdMark =
    mark->Option.mapOr(false, value =>
      thirdMarks->Array.some(number => Int.toFloat(number) == value)
    )
  if secondMark && wing.second->Null.toOption->Option.isNone {
    Some({...wing, second: Null.make(safeSide(mark == Some(Int.toFloat(0x01a7))))})
  } else if thirdMark && wing.third->Null.toOption->Option.isNone {
    let left = mark == Some(Int.toFloat(0x01af)) || mark == Some(Int.toFloat(0x01b1))
    Some({...wing, third: Null.make(safeSide(left))})
  } else {
    None
  }
}

let warnFirst = ({state, event}: context): decision<state> => {
  let (side, start) = opening.require(event.abilityId)
  let startsAbove = start == Above
  let wing = {...Fight.newWing(), first: Null.make(side), startsAbove}
  let alert = switch state.chain.twoA->Null.toOption {
  | Some(twoA) if Fight.inPhase(state, "superchain2a") =>
    authoredAlert(
      "wingTwoAFirst",
      ~options={
        durationMs: 7000.0,
        values: dict{
          "side": side,
          "first": twoA.first,
          "second": twoA.second,
          "movement": travel(twoA),
        },
      },
    )
  | _ => authoredAlert("wingSide." ++ side, ~options={durationMs: 7000.0})
  }
  {state: {...state, chain: {...state.chain, wing}}, alerts: [alert]}
}

let hasFirst = ({state}: context) => state.chain.wing.first->Null.toOption->Option.isSome
let warnPreview = ({state, event}: context): decision<state> =>
  switch collectWing(state.chain.wing, Fight.markerId(state, event.markerId)) {
  | Some(wing) =>
    let next = {...state, chain: {...state.chain, wing}}
    switch (wing.first->Null.toOption, wing.second->Null.toOption, wing.third->Null.toOption) {
    | (Some(first), Some(second), Some(third)) =>
      let secondMove = movement(first, second, wing.startsAbove)
      let thirdMove = movement(second, third, wing.startsAbove)
      {
        state: next,
        alerts: [
          authoredAlert(
            "wingAll",
            ~options={
              severity: Info,
              durationMs: 7000.0,
              values: dict{"first": first, "second": secondMove, "third": thirdMove},
            },
          ),
        ],
      }
    | (Some(first), Some(second), None) =>
      let second = movement(first, second, wing.startsAbove)
      {
        state: next,
        alerts: [
          authoredAlert(
            "wingNext",
            ~options={severity: Info, durationMs: 2000.0, values: dict{"second": second}},
          ),
        ],
      }
    | (Some(_), None, _) => {state: next}
    | _ => {}
    }
  | None => {}
  }

let warnAfterHit = ({state, event}: context): decision<state> => {
  let {wing, twoA} = state.chain
  if wing.casts->Array.includes(event.abilityId) {
    {}
  } else {
    let next = {
      ...state,
      chain: {...state.chain, wing: {...wing, casts: wing.casts->Array.concat([event.abilityId])}},
    }
    let firstHit = firstCasts->Array.includes(event.abilityId)
    let previous = firstHit ? wing.first : wing.second
    let following = firstHit ? wing.second : wing.third
    switch (previous->Null.toOption, following->Null.toOption) {
    | (Some(previous), Some(following)) =>
      let move = movement(previous, following, wing.startsAbove)
      let alert = switch twoA->Null.toOption {
      | Some(twoA) if Fight.inPhase(state, "superchain2a") && firstHit =>
        authoredAlert(
          "wingTwoAMid",
          ~options={
            durationMs: 2500.0,
            values: dict{"move": move, "direction": twoA.second, "movement": travel(twoA)},
          },
        )
      | Some(twoA) if Fight.inPhase(state, "superchain2a") =>
        authoredAlert(
          "wingTwoALast",
          ~options={
            durationMs: 2500.0,
            values: dict{"move": move, "direction": twoA.second, "party": twoA.formation},
          },
        )
      | _ => authoredAlert("wingMove." ++ move, ~options={durationMs: 2500.0})
      }
      {state: next, alerts: [alert]}
    | _ => {state: next}
    }
  }
}

let inTwoA = ({state}: context) =>
  Fight.inPhase(state, "superchain2a") && state.chain.twoA->Null.toOption->Option.isSome

let warnFormation = ({state}: context): decision<state> =>
  switch state.chain.twoA->Null.toOption {
  | Some(twoA) => {alerts: [authoredAlert("formation." ++ twoA.formation)]}
  | None => {}
  }

let rules = [
  bindAbility({
    id: "wing-first",
    eventKind: StartsUsing,
    match: {abilityId: Many(firstCasts), source: athena},
    postRun: warnFirst,
  }),
  bindMarkerObserver({
    id: "wing-preview",
    eventKind: HeadMarker,
    condition: hasFirst,
    postRun: warnPreview,
  }),
  bindExecution({
    id: "wing-after-hit",
    eventKind: ActionExecution,
    match: {abilityId: Many(firstCasts->Array.concat(middleCasts)), source: athena},
    postRun: warnAfterHit,
  }),
  bindExecution({
    id: "wing-third-formation",
    eventKind: ActionExecution,
    match: {abilityId: Many(finalCasts), source: athena},
    condition: inTwoA,
    suppressMs: Fixed(1000.0),
    postRun: warnFormation,
  }),
]
