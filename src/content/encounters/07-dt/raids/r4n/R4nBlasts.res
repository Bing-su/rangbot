open EncounterDefinition

type blastPlan = {count: int, durationMs: float}
type blasts = array<R4nMechanics.direction>
type state = Idle | Collecting(blastPlan, blasts) | Firing(blasts)
type count = {count: string}
type cast = {abilityId: string}
let empty = () => Idle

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
let startBlasts = ({event}: Mechanic.context<state, cast>) => Collecting(
  plans.require(event.abilityId),
  [],
)
let collectBlasts = ({event, localState}: Mechanic.context<state, count>): Mechanic.decision<
  state,
> =>
  switch localState {
  | Idle | Firing(_) => {}
  | Collecting(plan, prefix) =>
    let blasts = [...prefix, directions.require(event.count)]
    if blasts->Array.length == plan.count {
      {
        localState: Firing(blasts),
        alerts: [R4nMechanics.sequenceAlert(blasts, Duration(plan.durationMs))],
      }
    } else {
      {localState: Collecting(plan, blasts)}
    }
  }

// The first hit ends collection even when only a prefix was observed.
let advance = ({localState}: Mechanic.context<state, _>): Mechanic.decision<state> => {
  let blasts = switch localState {
  | Idle => []
  | Collecting(_, prefix) | Firing(prefix) => prefix
  }
  let alerts = switch (blasts[0], blasts[1]) {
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
  {localState: blasts->Array.length > 1 ? Firing(blasts->Array.slice(~start=1)) : Idle, alerts}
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
