open EncounterDefinition
module Fight = SouthHornState
module Rules = SouthHornRules
module Compass = CompassGeometry
type context = Fight.context
type state = Fight.state

let canDispel = ({world}: context) =>
  switch PhantomJob.current(world) {
  | Some(job) =>
    (job.effectId == "110D" && job.level >= 4.0) || (job.effectId == "14D7" && job.level >= 5.0)
  | None => false
  }
let dispel = ({event}: context): decision<state> => {
  alerts: [authoredAlert("dispel", ~options={severity: Info, values: dict{"name": event.target}})],
}
let dispelRule = (id, target, effectId) =>
  bindEffect({
    id,
    eventKind: GainsEffect,
    match: {effectId: One(effectId), target},
    condition: canDispel,
    postRun: dispel,
  })

let memory = matchAbility([("A3FC", "out"), ("A3FD", "in")])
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
    alerts: [authoredAlert("memory." ++ Fight.wedgeKey(wedge), ~options=info)],
  }
}
let sisyphusResoundingMemory_postRun = ({event, state}: context): decision<state> => {
  let values = dict{
    "place": memory.require(event.abilityId),
    "wedge": Fight.wedgeKey(state.sisyphusWedge),
  }
  {
    state: {...state, sisyphusWedge: Unknown},
    alerts: [authoredAlert("memoryCombined", ~options={severity: Info, values})],
  }
}

let rules = [
  dispelRule("berserker-dispel", "Crescent Berserker", "3D"),
  dispelRule("garula-dispel", "Neo Garula", "489"),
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
    match: {abilityId: Many(memory.keys), source: "Sisyphus"},
    task: {cancelOn: {triggerId: Many(["critical-encounter", "arena-unsealed"])}},
    delayMs: Fixed(300.0),
    postRun: sisyphusResoundingMemory_postRun,
  }),
]
