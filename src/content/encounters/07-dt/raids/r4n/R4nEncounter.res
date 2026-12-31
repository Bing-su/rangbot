open EncounterDefinition
module Compass = CompassGeometry

type state = R4nState.state
let boss = R4nState.boss
type huntContext = {event: Compass.point, state: state, nowMs: float}
type stateContext = {state: state}

let huntWindowMs = 15000.0
let hunt = ({event, state, nowMs}: huntContext): decision<state> =>
  if Math.abs(event.x -. 100.0) < 0.05 && Math.abs(event.y -. 100.0) < 0.05 {
    {}
  } else {
    switch state.witch {
    | CalledUntil(deadline) if nowMs < deadline => {}
    | Waiting(first, deadline) if nowMs < deadline =>
      switch R4nMechanics.witchHunt(first, event) {
      | None => {diagnostic: InsufficientEvidence}
      | Some(pattern) =>
        let key = pattern.outToIn ? "outToIn" : "inToOut"
        {
          state: {...state, witch: CalledUntil(nowMs +. huntWindowMs)},
          alerts: [
            authoredAlert(key, ~options={severity: Info, values: dict{"dir": pattern.direction}}),
          ],
        }
      }
    | _ => {state: {...state, witch: Waiting({x: event.x, y: event.y}, nowMs +. huntWindowMs)}}
    }
  }

let encounter = define({
  id: "dt-raid-r4n",
  zoneId: Zone("4CF"),
  initialState: R4nState.initialState,
  triggers: [
    ...R4nBlasts.rules,
    ...R4nCleaves.rules,
    onHeadMarker("stack", Many(["00A1", "013C"]), stack()),
    onHeadMarker("spread", One("0159"), spread(), ~suppressMs=5000.0),
    onHeadMarker("tankbuster", One("01D7"), tankBuster()),
    onCast("wrath-of-zeus", {abilityId: One("92C7"), source: boss}, aoe()),
    onActionExecution("left-roll", {abilityId: One("92AC"), source: boss}, callout("west")),
    onActionExecution("right-roll", {abilityId: One("92AB"), source: boss}, callout("east")),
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
      updateState: ({state}: stateContext) => {...state, witch: Idle},
    }),
  ],
})
