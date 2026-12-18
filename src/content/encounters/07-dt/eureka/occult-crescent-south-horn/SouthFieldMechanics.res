open EncounterDefinition
module Fight = SouthHornState
module Rules = SouthHornRules
module Compass = CompassGeometry
type context = Fight.context
type state = Fight.state

let canDispel = ({world}: context) =>
  switch Fight.phantomJob(world) {
  | Some(job) =>
    (job.effectId == "110D" && job.level >= 4.0) || (job.effectId == "14D7" && job.level >= 5.0)
  | None => false
  }
let dispel = ({event}: context): decision<state> => {
  alerts: [authoredAlert("dispel", ~options={severity: Info, values: dict{"name": event.target}})],
}
let berserkerDispel_condition = canDispel
let garulaDispel_condition = canDispel
let berserkerDispel_postRun = dispel
let garulaDispel_postRun = dispel

let sisyphusThunderousWedge_postRun = ({event, state}: context): decision<state> => {
  let wedge: Fight.wedge = switch event.heading {
  | Compass.Measured(heading) =>
    Fight.isCardinal(Fight.direction8(Compass.headingBearingRadians(heading)))
      ? Intercards
      : Cardinals
  | _ => Unknown
  }
  {
    state: {...state, sisyphusWedge: wedge},
    alerts: [authoredAlert("memory." ++ Fight.wedgeKey(wedge), ~options=Rules.info)],
  }
}
let sisyphusResoundingMemory_postRun = ({event, state}: context): decision<state> => {
  let values = dict{
    "place": event.abilityId == "A3FC" ? "out" : "in",
    "wedge": Fight.wedgeKey(state.sisyphusWedge),
  }
  {
    state: {...state, sisyphusWedge: Unknown},
    alerts: [authoredAlert("memoryCombined", ~options={severity: Info, values})],
  }
}

let rules = [
  bindEffect({
    id: "berserker-dispel",
    eventKind: GainsEffect,
    match: {effectId: One("3D"), target: "Crescent Berserker"},
    condition: berserkerDispel_condition,
    postRun: berserkerDispel_postRun,
  }),
  bindEffect({
    id: "garula-dispel",
    eventKind: GainsEffect,
    match: {effectId: One("489"), target: "Neo Garula"},
    condition: garulaDispel_condition,
    postRun: garulaDispel_postRun,
  }),
  bindAbility({
    id: "sisyphus-thunderous-wedge",
    eventKind: StartsUsing,
    match: {abilityId: One("A3FA"), source: "Sisyphus"},
    suppressMs: Fixed(1000.0),
    postRun: sisyphusThunderousWedge_postRun,
  }),
  bindAbility({
    id: "sisyphus-resounding-memory",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A3FC", "A3FD"]), source: "Sisyphus"},
    task: {cancelOn: {triggerId: Many(["critical-encounter", "arena-unsealed"])}},
    delayMs: Fixed(300.0),
    postRun: sisyphusResoundingMemory_postRun,
  }),
]
