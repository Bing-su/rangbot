open EncounterDefinition
module Compass = CompassGeometry

type state = R4nState.state
let boss = R4nState.boss
type huntContext = {event: Compass.point, state: state, nowMs: float}
type stateContext = {state: state}

let hunt = ({event, state, nowMs}: huntContext): decision<state> =>
  if (
    nowMs < state.witchUntilMs ||
      (Compass.absolute(event.x -. 100.0) < 0.05 && Compass.absolute(event.y -. 100.0) < 0.05)
  ) {
    {}
  } else {
    let point: R4nState.markPoint = {x: event.x, y: event.y, atMs: nowMs}
    switch state.witchFirst->Null.toOption {
    | Some(first) if nowMs -. first.atMs < 15000.0 =>
      switch R4nMechanics.witchHunt({x: first.x, y: first.y}, event) {
      | None => {diagnostic: InsufficientEvidence}
      | Some(pattern) =>
        let key = pattern.outToIn ? "outToIn" : "inToOut"
        {
          state: {...state, witchFirst: Null.null, witchUntilMs: nowMs +. 15000.0},
          alerts: [
            authoredAlert(key, ~options={severity: Info, values: dict{"dir": pattern.direction}}),
          ],
        }
      }
    | _ => {state: {...state, witchFirst: Null.make(point)}}
    }
  }

let encounter = define({
  id: "dt-raid-r4n",
  zoneId: Zone("4CF"),
  initialState: R4nState.initialState,
  triggers: [
    ...R4nBlasts.rules,
    ...R4nCleaves.rules,
    bindMarker({
      id: "stack",
      eventKind: HeadMarker,
      match: {markerId: Many(["00A1", "013C"])},
      response: stack(),
    }),
    bindMarker({
      id: "spread",
      eventKind: HeadMarker,
      match: {markerId: One("0159")},
      suppressMs: Fixed(5000.0),
      response: spread(),
    }),
    bindMarker({
      id: "tankbuster",
      eventKind: HeadMarker,
      match: {markerId: One("01D7")},
      response: tankBuster({}),
    }),
    onCast("wrath-of-zeus", {abilityId: One("92C7"), source: boss}, aoe()),
    onActionEffect("left-roll", {abilityId: One("92AC"), source: boss}, callout("west")),
    onActionEffect("right-roll", {abilityId: One("92AB"), source: boss}, callout("east")),
    bindCastExtra({
      id: "witch-hunt",
      eventKind: StartsUsingExtra,
      match: {id: One("92B5")},
      postRun: hunt,
    }),
    bindAbility({
      id: "witch-hunt-reset",
      eventKind: StartsUsing,
      match: {abilityId: One("92B4"), source: boss},
      updateState: ({state}: stateContext) => {...state, witchFirst: Null.null, witchUntilMs: 0.0},
    }),
  ],
})
