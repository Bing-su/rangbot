open EncounterDefinition

type state = R4nState.state
let boss = enemy(R4nState.boss)
type count = {count: string}
type context<'event> = {event: 'event, state: state}
type stateContext = {state: state}

let triple: R4nState.blastPlan = {count: 3, durationMs: 14400.0}
let fourfold: R4nState.blastPlan = {count: 4, durationMs: 18900.0}
let fivefold: R4nState.blastPlan = {count: 5, durationMs: 23200.0}
let volleys = [
  ("92AD", triple),
  ("92B0", triple),
  ("9B4F", fourfold),
  ("9B55", fourfold),
  ("9B56", fivefold),
  ("9B57", fivefold),
]
let directions = matchCounts([("2D3", "S"), ("2D4", "N")])

let startBlasts = (state: state, plan) => {...state, collecting: Null.make(plan), blasts: []}
let collectBlasts = ({event, state}: context<count>): decision<state> =>
  switch state.collecting->Null.toOption {
  | None => {}
  | Some(plan) =>
    let blasts = [...state.blasts, directions.require(event.count)]
    if blasts->Array.length == plan.count {
      {
        state: {...state, blasts, collecting: Null.null},
        alerts: [R4nMechanics.sequenceAlert(blasts, Duration(plan.durationMs))],
      }
    } else {
      {state: {...state, blasts}}
    }
  }

// The first hit ends collection even when only a prefix was observed.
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
  {state: {...state, blasts: state.blasts->Array.slice(~start=1), collecting: Null.null}, alerts}
}

let rules = [
  boss.casts(volleys).on("blast-sequence-start", Collect(startBlasts)),
  bindCountedEffect({
    id: "blast-sequence-collect",
    eventKind: GainsEffect,
    match: {effectId: One("B9A"), count: Many(directions.keys)},
    postRun: collectBlasts,
  }),
  bindExecution({
    id: "wicked-cannon",
    eventKind: ActionExecution,
    match: {abilityId: Many(["4E40", "9BBE", "9A2F", "9BAC", "92AE", "92AF"]), source: boss.name},
    suppressMs: Fixed(1000.0),
    postRun: advance,
  }),
]
