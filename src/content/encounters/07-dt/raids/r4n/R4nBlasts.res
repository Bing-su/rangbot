open EncounterDefinition

type blastPlan = {count: int, durationMs: float}
type state = {collecting: Null.t<blastPlan>, blasts: array<R4nMechanics.direction>}
type count = {count: string}
type cast = {abilityId: string}
let empty = () => {collecting: Null.null, blasts: []}

let triple: blastPlan = {count: 3, durationMs: 14400.0}
let fourfold: blastPlan = {count: 4, durationMs: 18900.0}
let fivefold: blastPlan = {count: 5, durationMs: 23200.0}
let volleys = [
  ("92AD", triple),
  ("92B0", triple),
  ("9B4F", fourfold),
  ("9B55", fourfold),
  ("9B56", fivefold),
  ("9B57", fivefold),
]
let directions = matchCounts([("2D3", "S"), ("2D4", "N")])

let plans = matchAbility(volleys)
let startBlasts = ({event}: Mechanic.context<state, cast>) => {
  collecting: Null.make(plans.require(event.abilityId)),
  blasts: [],
}
let collectBlasts = ({event, localState}: Mechanic.context<state, count>): Mechanic.decision<
  state,
> =>
  switch localState.collecting->Null.toOption {
  | None => {}
  | Some(plan) =>
    let blasts = [...localState.blasts, directions.require(event.count)]
    if blasts->Array.length == plan.count {
      {
        localState: {blasts, collecting: Null.null},
        alerts: [R4nMechanics.sequenceAlert(blasts, Duration(plan.durationMs))],
      }
    } else {
      {localState: {...localState, blasts}}
    }
  }

// The first hit ends collection even when only a prefix was observed.
let advance = ({localState}: Mechanic.context<state, _>): Mechanic.decision<state> => {
  let alerts = switch (localState.blasts->Array.get(0), localState.blasts->Array.get(1)) {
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
  {localState: {blasts: localState.blasts->Array.slice(~start=1), collecting: Null.null}, alerts}
}

let sequence = Mechanic.make(
  ~id="blast-sequence",
  ~initial=empty,
  [
    Mechanic.cast({
      match: {abilityId: Many(plans.keys), source: R4nState.boss},
      collect: startBlasts,
    }),
    Mechanic.countedGain({
      match: {effectId: One("B9A"), count: Many(directions.keys)},
      postRun: collectBlasts,
    }),
    Mechanic.execution({
      id: "wicked-cannon",
      match: {
        abilityId: Many(["4E40", "9BBE", "9A2F", "9BAC", "92AE", "92AF"]),
        source: R4nState.boss,
      },
      suppressMs: 1000.0,
      postRun: advance,
    }),
  ],
)
