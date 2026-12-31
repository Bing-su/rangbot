open EncounterDefinition
module Fight = R12sState
module Rules = R12sRules
type state = Fight.state
type context = Fight.context
let settings = R12sSettings.settings
let initialState = Fight.initialState

let lindwurm = enemy("Lindwurm")
let lindschrat = enemy("Lindschrat")

let phases = matchAbility([
  ("BEC0", Fight.CurtainCall),
  ("B4C6", Fight.Slaughtershed),
  ("B4DC", Fight.Replication1),
  ("B509", Fight.Idyllic),
])
let observePhase = ({event, state}: context) =>
  phases.get(event.abilityId)->Option.mapOr(state, phase => Fight.advancePhase(state, phase))

let phaseTracker = observeCastAndExecution({
  id: "phase-tracker",
  source: lindwurm.name,
  castAbilityId: Many(phases.keys),
  updateState: observePhase,
})

type entranceEffect = {
  match: effectMatch,
  condition: context => bool,
  instance: Fight.event => string,
  postRun: context => decision<state>,
}
type entranceCast = {
  match: castMatch,
  instance: Fight.event => string,
  suppressMs: interval<context>,
  postRun: context => decision<state>,
}
type entrance = {
  @as("GainsEffect") assignment: entranceEffect,
  @as("StartsUsing") pattern: entranceCast,
}

let mitoticPhase_rule = bindEventGroup({
  id: "mitotic-phase",
  events: (
    {
      assignment: {
        match: {effectId: One("DE6")},
        condition: (context: context) =>
          Fight.isYou(context) && R12sDoorboss.cleaveFor(context.event.count) == None,
        instance: _ => "assignment",
        postRun: ({event, state}: context) => {
          let assignment = R12sEntrance.towerAssignment(event.count)
          let next = {...state, towerAssignment: assignment}
          switch assignment->Null.toOption {
          | None => {state: next, diagnostic: InsufficientEvidence}
          | Some(assignment) =>
            let key = R12sEntrance.towerKey(assignment) ++ "Tower"
            {
              state: next,
              alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 10000.0})],
            }
          }
        },
      },
      pattern: {
        match: {abilityId: Many(["B4A1", "B4A2"])},
        instance: _ => "pattern",
        suppressMs: Fixed(5000.0),
        postRun: ({event, state}: context) => {
          let pattern: R12sEntrance.entrancePattern =
            event.abilityId == "B4A1" ? Cardinal : Intercardinal
          switch R12sEntrance.solveEntrance(state.towerAssignment, pattern) {
          | Some(direction) =>
            announce(CompassGeometry.directionMessageKey(direction), ~options=info)
          | None => Rules.insufficient
          }
        },
      },
    }: entrance
  ),
})

let rottingFlesh_updateState = ({state}: context) => {...state, hasRot: Null.make(true)}
let curtainCallBurstingCollect_condition = context =>
  Fight.isCurtain(context) && Fight.isYou(context)
let curtainCallBurstingCollect_updateState = ({state}: context) =>
  state.hasRot->Null.toOption == Some(true) ? state : {...state, hasRot: Null.make(false)}

let ravenousReachTwo_condition = Fight.isCurtain
let ravenousReachTwo_postRun = ({event, state}: context): decision<state> => {
  let hitEast = Rules.reachHitSide.require(event.abilityId) == #East
  switch state.hasRot->Null.toOption {
  | None => {
      alerts: [authoredAlert(hitEast ? "rotUnknownEast" : "rotUnknownWest")],
      diagnostic: InsufficientEvidence,
    }
  | Some(true) => announce(hitEast ? "getHitEast" : "getHitWest")
  | Some(false) => announce(hitEast ? "safeWest" : "safeEast")
  }
}

let mutation_updateState = ({event, state}: context) => {
  ...state,
  mutation: Null.make(event.effectId == "12A1" ? Fight.Alpha : Fight.Beta),
}
let mutation_postRun = ({event}: context): decision<state> => {
  let key = event.effectId == "12A1" ? "mutationAlpha" : "mutationBeta"
  {alerts: [authoredAlert(key, ~options={severity: Info, speechKey: key ++ "Speech"})]}
}
let hotBlooded_postRun = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert("global.stopMoving", ~options={severity: Alarm, durationMs: event.durationMs}),
  ],
}

// Source mappings have synthetic coverage. Live ACT validation is tracked in the content provenance.

let rules =
  R12sDoorboss.rules
  ->Array.concat(R12sSlaughtershed.rules)
  ->Array.concat(R12sSobatRules.rules)
  ->Array.concat(R12sFlesh.rules)
  ->Array.concat(R12sFirstReplication.rules)
  ->Array.concat(R12sMana.rules)
  ->Array.concat(R12sMeteorRules.rules)
  ->Array.concat(R12sIdyllic.rules)
  ->Array.concat(R12sReplication.rules)
  ->Array.concat([
    phaseTracker,
    lindwurm.cast(
      "the-fixer",
      ["B4D7"],
      bigAoe(~options={severity: Alert, durationMs: 4700.0}, ()),
    ),
    lindwurm.cast("splattershed", ["B9C3", "B9C4"], aoe()),
    mitoticPhase_rule,
    bindEffect({
      id: "rotting-flesh",
      eventKind: GainsEffect,
      match: {effectId: One("129B")},
      condition: Fight.isYou,
      updateState: rottingFlesh_updateState,
      alert: authoredAlert("rottingFlesh", ~options={severity: Info, durationMs: 10000.0}),
    }),
    bindEffect({
      id: "curtain-call-bursting-collect",
      eventKind: GainsEffect,
      match: {effectId: One("1299")},
      condition: curtainCallBurstingCollect_condition,
      updateState: curtainCallBurstingCollect_updateState,
    }),
    bindExecution({
      id: "ravenous-reach-2",
      eventKind: ActionExecution,
      match: {abilityId: Many(Rules.reachHitSide.keys), source: lindwurm.name},
      condition: ravenousReachTwo_condition,
      postRun: ravenousReachTwo_postRun,
    }),
    lindwurm.cast("curtain-call-spreads", ["BEC0"], callout("baitPuddles", ~options=info)),
    lindwurm.cast("slaughtershed", ["B4C6", "B4C3"], bigAoe(~options={severity: Alert}, ())),
    lindwurm.execute(
      "refreshing-overkill",
      ["B539"],
      bigAoe(~options={severity: Alert, durationMs: 5000.0}, ()),
      ~suppressMs=9999000.0,
    ),
    lindwurm.cast("arcadia-aflame", ["B528"], bigAoe(~options={severity: Alert}, ())),
    bindEffect({
      id: "mutation",
      eventKind: GainsEffect,
      match: {effectId: Many(["12A1", "12A3"])},
      condition: Fight.isYou,
      updateState: mutation_updateState,
      postRun: mutation_postRun,
    }),
    lindwurm.cast(
      "idyllic-dream",
      ["B509"],
      bigAoe(~options={severity: Alert, durationMs: 4700.0}, ()),
    ),
    lindwurm.cast("arcadian-arcanum", ["B529"], spread()),
    bindEffect({
      id: "hot-blooded",
      eventKind: GainsEffect,
      match: {effectId: One("12A0")},
      condition: Fight.isYou,
      postRun: hotBlooded_postRun,
    }),
    lindwurm.cast(
      "arcadian-hell-1",
      ["B533"],
      aoe(~options={durationMs: 4700.0}, ()),
      ~suppressMs=9999000.0,
    ),
    lindschrat.cast(
      "arcadian-hell-2",
      ["B535"],
      bigAoe(~options={durationMs: 4700.0}, ()),
      ~suppressMs=9999000.0,
    ),
  ])

let encounter = define({
  id: "dt-raid-r12s",
  zoneId: Zone("52F"),
  settings,
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
