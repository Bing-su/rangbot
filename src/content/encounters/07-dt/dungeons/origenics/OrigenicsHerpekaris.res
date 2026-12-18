open EncounterDefinition
type state = OrigenicsState.state
type stateContext = {state: state}
type sweep = {abilityId: string}
type sweepContext = {state: state, event: sweep}

let boss = "Herpekaris"
let cast = castFrom(boss)
let safeSides = matchAbility([("8E71", "left"), ("8E72", "right"), ("8E73", "frontOrSides")])
let sweepIds = Many(safeSides.keys)

let firstSweep = ({event}: sweepContext): option<decision<state>> =>
  safeSides.get(event.abilityId)->Option.map(side => {
    let alert =
      side == "frontOrSides"
        ? authoredAlert("frontOrSides", ~options={durationMs: 7000.0})
        : authoredAlert("sideAvoidFront", ~options={durationMs: 7000.0, values: dict{"side": side}})
    {alerts: [alert]}
  })

let followup = ({state}: stateContext): decision<state> => {
  let alert = switch (state.sweeps->Array.get(1), state.sweeps->Array.get(2)) {
  | (Some(second), Some(third)) if second == "frontOrSides" || third == "frontOrSides" =>
    let side = second == "frontOrSides" ? third : second
    authoredAlert("sideAvoidRear", ~options={durationMs: 4500.0, values: dict{"side": side}})
  | (Some(second), Some(_)) =>
    let key = second == "left" ? "leftRightAvoidRear" : "rightLeftAvoidRear"
    authoredAlert(key, ~options={durationMs: 4500.0})
  | _ => authoredAlert("watchRemainingSweeps", ~options={durationMs: 4500.0})
  }
  {alerts: [alert]}
}

let collect = ({event, state}: sweepContext): option<decision<state>> =>
  switch safeSides.get(event.abilityId) {
  | Some(direction) if !Array.includes(state.sweeps, direction) =>
    let sweeps = state.sweeps->Array.concat([direction])
    let next = {...state, sweeps}
    switch sweeps {
    | [first, second, third] =>
      Some({
        state: next,
        alerts: [
          authoredAlert(
            "sweepSequence",
            ~options={
              severity: Info,
              durationMs: 8000.0,
              values: dict{"first": first, "second": second, "third": third},
            },
          ),
        ],
      })
    | _ => Some({state: next})
    }
  | _ => None
  }

let rules = [
  bindAbility({
    id: "strident-shriek",
    eventKind: StartsUsing,
    match: {abilityId: One("8EA7"), source: boss},
    updateState: ({state}: stateContext) => {...state, sweeps: []},
    response: aoe(),
  }),
  cast("collective-agony", One("8E79"), stack()),
  cast("convulsive-crush", One("8EA6"), tankBuster()),
  onCast(
    "poison-heart",
    {abilityId: One("9421"), source: boss},
    spread(),
    ~condition=isTarget,
    ~task={cancelOn: DungeonArena.cancelOnOpening},
    ~delayMs=Fixed(3000.0),
  ),
  cast("venomspill-right", Many(["924B", "8E66"]), goLeft()),
  cast("venomspill-left", Many(["8E64", "8E65"]), goRight()),
  bindExecutionDecision({
    id: "sweeps-first",
    eventKind: ActionExecution,
    match: {abilityId: sweepIds, source: boss},
    suppressMs: Fixed(10000.0),
    postRun: firstSweep,
  }),
  bindExecution({
    id: "sweeps-followup",
    eventKind: ActionExecution,
    match: {abilityId: sweepIds, source: boss},
    task: {cancelOn: DungeonArena.cancelOnOpening},
    delayMs: Fixed(7100.0),
    suppressMs: Fixed(10000.0),
    postRun: followup,
  }),
  bindAbilityDecision({
    id: "sweep-sequence",
    eventKind: StartsUsing,
    match: {abilityId: sweepIds, source: boss},
    postRun: collect,
  }),
]
