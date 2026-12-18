open EncounterDefinition

type state = R4nState.state
let boss = R4nState.boss
type ability = {abilityId: string}
type count = {count: string}
type context<'event> = {event: 'event, state: state}
type stateContext = {state: state}

let startBlasts = ({event, state}: context<ability>) => {
  let expectedBlasts = switch event.abilityId {
  | "92AD" | "92B0" => 3
  | "9B4F" | "9B55" => 4
  | _ => 5
  }
  {...state, expectedBlasts, blasts: []}
}

let collectBlasts = ({event, state}: context<count>): decision<state> => {
  let direction = event.count == "2D3" ? "S" : "N"
  let directions = state.blasts->Array.concat([direction])
  let ready = directions->Array.length == state.expectedBlasts
  let durationMs = switch state.expectedBlasts {
  | 3 => 14400.0
  | 4 => 18900.0
  | _ => 23200.0
  }
  {
    state: {...state, blasts: directions, expectedBlasts: ready ? 0 : state.expectedBlasts},
    alerts: ready ? [R4nMechanics.sequenceAlert(directions, Duration(durationMs))] : [],
  }
}

let advance = ({state}: stateContext): decision<state> => {
  let alerts = switch (state.blasts->Array.get(0), state.blasts->Array.get(1)) {
  | (Some(current), Some(next)) =>
    let severity = current == next ? Info : Alert
    [
      authoredAlert(
        CompassGeometry.directionMessageKey(next),
        ~options={severity, durationMs: 2000.0},
      ),
    ]
  | _ => []
  }
  {state: {...state, blasts: state.blasts->Array.slice(~start=1), expectedBlasts: 0}, alerts}
}

let rules = [
  bindAbility({
    id: "blast-sequence-start",
    eventKind: StartsUsing,
    match: {abilityId: Many(["92AD", "92B0", "9B4F", "9B55", "9B56", "9B57"]), source: boss},
    updateState: startBlasts,
  }),
  bindCountedEffect({
    id: "blast-sequence-collect",
    eventKind: GainsEffect,
    match: {effectId: One("B9A"), count: Many(["2D3", "2D4"])},
    condition: ({state}: context<count>) => state.expectedBlasts > 0,
    postRun: collectBlasts,
  }),
  bindExecution({
    id: "wicked-cannon",
    eventKind: ActionExecution,
    match: {abilityId: Many(["4E40", "9BBE", "9A2F", "9BAC", "92AE", "92AF"]), source: boss},
    suppressMs: Fixed(1000.0),
    postRun: advance,
  }),
]
