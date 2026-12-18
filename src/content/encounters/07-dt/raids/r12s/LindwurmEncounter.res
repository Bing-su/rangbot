open EncounterDefinition
module Fight = LindwurmState
module Rules = LindwurmRules
type state = Fight.state
type context = Fight.context
let settings = LindwurmSettings.settings
let initialState = Fight.initialState

let phases = Map.fromArray([
  ("BEC0", Fight.CurtainCall),
  ("B4C6", Fight.Slaughtershed),
  ("B4DC", Fight.Replication1),
  ("B509", Fight.Idyllic),
])
let observePhase = ({event, state}: context) =>
  phases->Map.get(event.abilityId)->Option.mapOr(state, phase => Fight.advancePhase(state, phase))

let phaseTracker_rule = CastActionGroup.bind({
  id: "phase-tracker",
  eventGroup: "phaseTransition",
  match: {abilityId: Many(["BEC0", "B4C6", "B4DC", "B509"]), source: "Lindwurm"},
  events: {cast: {updateState: observePhase}, effect: {updateState: observePhase}},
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

let mitoticPhase_rule = Rules.group({
  id: "mitotic-phase",
  eventGroup: "entrance",
  events: (
    {
      assignment: {
        match: {effectId: One("DE6")},
        condition: (context: context) =>
          Fight.isYou(context) &&
          !(["40C", "40D", "40E", "40F"]->Array.includes(context.event.count)),
        instance: _ => "assignment",
        postRun: ({event, state}: context) => {
          let assignment = LindwurmEntrance.towerAssignment(event.count)
          let next = {...state, towerAssignment: assignment}
          switch assignment->Null.toOption {
          | None => {state: next, diagnostic: InsufficientEvidence}
          | Some(assignment) =>
            let key = LindwurmEntrance.towerKey(assignment) ++ "Tower"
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
          let pattern: LindwurmEntrance.entrancePattern =
            event.abilityId == "B4A1" ? Cardinal : Intercardinal
          switch LindwurmEntrance.solveEntrance(state.towerAssignment, pattern) {
          | Some(direction) => Rules.infoAlert("global.dir" ++ direction)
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
  let east = event.abilityId == "B49A"
  switch state.hasRot->Null.toOption {
  | None => {
      alerts: [authoredAlert(east ? "rotUnknownEast" : "rotUnknownWest")],
      diagnostic: InsufficientEvidence,
    }
  | Some(true) => Rules.alert(east ? "getHitEast" : "getHitWest")
  | Some(false) => Rules.alert(east ? "safeWest" : "safeEast")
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
  LindwurmDoorboss.rules
  ->Array.concat(LindwurmSlaughtershed.rules)
  ->Array.concat(LindwurmSobat.rules)
  ->Array.concat(LindwurmFlesh.rules)
  ->Array.concat(LindwurmFirstReplication.rules)
  ->Array.concat(LindwurmMana.rules)
  ->Array.concat(LindwurmMeteor.rules)
  ->Array.concat(LindwurmIdyllic.rules)
  ->Array.concat(LindwurmReplication.rules)
  ->Array.concat([
    phaseTracker_rule,
    onCast(
      "the-fixer",
      {abilityId: One("B4D7"), source: "Lindwurm"},
      bigAoe(~options={severity: Alert, durationMs: 4700.0}, ()),
    ),
    onCast("splattershed", {abilityId: Many(["B9C3", "B9C4"]), source: "Lindwurm"}, aoe()),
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
    bindAbility({
      id: "ravenous-reach-2",
      eventKind: ActionEffect,
      match: {abilityId: Many(["B49A", "B49B"]), source: "Lindwurm"},
      condition: ravenousReachTwo_condition,
      postRun: ravenousReachTwo_postRun,
    }),
    bindAbility({
      id: "curtain-call-spreads",
      eventKind: StartsUsing,
      match: {abilityId: One("BEC0"), source: "Lindwurm"},
      alert: authoredAlert("baitPuddles", ~options={severity: Info}),
    }),
    onCast(
      "slaughtershed",
      {abilityId: Many(["B4C6", "B4C3"]), source: "Lindwurm"},
      bigAoe(~options={severity: Alert}, ()),
    ),
    bindAbility({
      id: "refreshing-overkill",
      eventKind: ActionEffect,
      match: {abilityId: One("B539"), source: "Lindwurm"},
      suppressMs: Fixed(9999000.0),
      response: bigAoe(~options={severity: Alert, durationMs: 5000.0}, ()),
    }),
    onCast(
      "arcadia-aflame",
      {abilityId: One("B528"), source: "Lindwurm"},
      bigAoe(~options={severity: Alert}, ()),
    ),
    bindEffect({
      id: "mutation",
      eventKind: GainsEffect,
      match: {effectId: Many(["12A1", "12A3"])},
      condition: Fight.isYou,
      updateState: mutation_updateState,
      postRun: mutation_postRun,
    }),
    onCast(
      "idyllic-dream",
      {abilityId: One("B509"), source: "Lindwurm"},
      bigAoe(~options={severity: Alert, durationMs: 4700.0}, ()),
    ),
    onCast("arcadian-arcanum", {abilityId: One("B529"), source: "Lindwurm"}, spread()),
    bindEffect({
      id: "hot-blooded",
      eventKind: GainsEffect,
      match: {effectId: One("12A0")},
      condition: Fight.isYou,
      postRun: hotBlooded_postRun,
    }),
    bindAbility({
      id: "arcadian-hell-1",
      eventKind: StartsUsing,
      match: {abilityId: One("B533"), source: "Lindwurm"},
      suppressMs: Fixed(9999000.0),
      response: aoe(~options={durationMs: 4700.0}, ()),
    }),
    bindAbility({
      id: "arcadian-hell-2",
      eventKind: StartsUsing,
      match: {abilityId: One("B535"), source: "Lindschrat"},
      suppressMs: Fixed(9999000.0),
      response: bigAoe(~options={durationMs: 4700.0}, ()),
    }),
  ])

let encounter = define({
  id: "dt-raid-r12s",
  zoneId: Zone("52F"),
  settings,
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
