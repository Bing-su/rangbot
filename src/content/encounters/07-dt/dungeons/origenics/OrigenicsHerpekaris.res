open EncounterDefinition
type state = OrigenicsState.state
type stateContext = {state: state}
module Sweeps = OrigenicsSweeps
let boss = enemy("Herpekaris")

let firstSweep = ({event}: executionCheck<state, _>): decision<state> => {
  let side = Sweeps.direction(event.abilityId)
  {alerts: [Sweeps.first(side)]}
}

let collect = ({event, state}: mappedCastContext<state>): decision<state> =>
  switch Sweeps.collect(state.sweeps, Sweeps.direction(event.abilityId)) {
  | None => {}
  | Some((sweeps, alerts)) => {state: {...state, sweeps}, alerts}
  }

let rules = [
  boss.cast("strident-shriek", ["8EA7"], aoe(), ~updateState=({state}: stateContext) => {
    ...state,
    sweeps: Sweeps.empty(),
  }),
  boss.cast("collective-agony", ["8E79"], stack()),
  boss.cast("convulsive-crush", ["8EA6"], tankBuster()),
  boss.cast(
    "poison-heart",
    ["9421"],
    spread(),
    ~condition=isTarget,
    ~cancelOn=DungeonArena.cancelOnOpening,
    ~at=AfterStart(3000.0),
  ),
  boss.cast("venomspill-right", ["924B", "8E66"], goLeft()),
  boss.cast("venomspill-left", ["8E64", "8E65"], goRight()),
  boss.decideExecution("sweeps-first", Sweeps.ids, firstSweep, ~suppressMs=10000.0),
  boss.decideExecution(
    "sweeps-followup",
    Sweeps.ids,
    ({state}: executionCheck<state, _>) => {alerts: [Sweeps.followup(state.sweeps)]},
    ~cancelOn=DungeonArena.cancelOnOpening,
    ~delayMs=7100.0,
    ~suppressMs=10000.0,
  ),
  boss.decideCast("sweep-sequence", Sweeps.ids, collect),
]
