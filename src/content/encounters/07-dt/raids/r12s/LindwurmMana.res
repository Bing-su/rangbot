open EncounterDefinition
module Fight = LindwurmState
module Model = LindwurmManaModel
module Rules = LindwurmRules
type context = Fight.context
type state = Fight.state

type add = {match: combatantNameMatch, updateState: context => state}
type extra = {match: castExtraMatch, postRun: context => decision<state>}
type removal = {condition: context => bool, updateState: context => state}
type sphereEvents = {
  @as("AddedCombatant") added: add,
  @as("AbilityExtra") placed: extra,
  @as("RemovedCombatant") removed: removal,
}

let spawn = ({event, state, world}: context) =>
  switch (Fight.actorId(world, event.id), Model.sphereType(event.npcBaseId)) {
  | (Some(id), Some(element)) =>
    let spheres = state.mana.spheres->Dict.copy
    spheres->Dict.set(id, {element, point: Null.null})
    {...state, mana: {...state.mana, spheres}}
  | _ => state
  }
let place = ({event, state, world}: context): decision<state> => {
  let mana = state.mana
  let seen =
    Fight.actorId(world, event.sourceId)->Option.flatMap(id =>
      mana.spheres->Dict.get(id)->Option.map(sphere => (id, sphere))
    )
  switch (seen, Fight.point(event.x, event.y)) {
  | (Some((id, sphere)), Some(point)) =>
    let spheres = mana.spheres->Dict.copy
    spheres->Dict.set(id, {...sphere, point: Null.make(point)})
    let plan = switch mana.plan->Null.toOption {
    | Some(plan) => Null.make(plan)
    | None => Model.solveMana(spheres)->Null.fromOption
    }
    {state: {...state, mana: {spheres, plan}}}
  | _ => Rules.insufficient
  }
}

let known = ({event, state, world}: context) =>
  Fight.actorId(world, event.id)->Option.mapOr(false, id => state.mana.spheres->Dict.has(id))

let remove = ({event, state, world}: context) =>
  switch Fight.actorId(world, event.id) {
  | None => state
  | Some(id) =>
    let spheres = state.mana.spheres->Dict.copy
    spheres->Dict.delete(id)
    {...state, mana: {...state.mana, spheres}}
  }

let manaSpheres_rule = Rules.group({
  id: "mana-spheres",
  eventGroup: "manaSpheres",
  events: (
    {
      added: {match: {name: "Mana Sphere"}, updateState: spawn},
      placed: {match: {id: One("B4FD")}, postRun: place},
      removed: {condition: known, updateState: remove},
    }: sphereEvents
  ),
})

let blackHoleShapes_postRun = ({state}: context): decision<state> =>
  switch state.mutation->Null.toOption {
  | None => Rules.insufficient
  | Some(mutation) =>
    let key = "manaShapes" ++ Fight.mutationKey(mutation)
    let (key, values) = switch state.mana.plan->Null.toOption {
    | Some({popSide, blackHole, elements: [first, second]}) => (
        key ++ "Plan",
        dict{
          "popSide": Model.sideKey(popSide),
          "blackHole": Model.sideKey(blackHole),
          "firstElement": Model.elementKey(first),
          "secondElement": Model.elementKey(second),
        },
      )
    | _ => (key, dict{})
    }
    {alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 8300.0, values})]}
  }

let blackHole = (state: state) =>
  state.mana.plan->Null.toOption->Option.map(plan => Model.sideKey(plan.blackHole))
let firstBlackHole_postRun = ({state}: context): decision<state> =>
  switch state.mutation->Null.toOption {
  | None => Rules.insufficient
  | Some(mutation) =>
    let hole = blackHole(state)
    let suffix = Option.isSome(hole) ? "Plan" : ""
    let values = dict{"blackHole": hole->Option.getOr("unknown")}
    {
      alerts: [
        authoredAlert(
          "manaBlackHole" ++ Fight.mutationKey(mutation) ++ suffix,
          ~options={durationMs: 15000.0, values},
        ),
      ],
    }
  }

let bloodWakeningFollowup_postRun = ({state}: context): decision<state> => {
  let hole = blackHole(state)
  let key = Option.isNone(hole) ? "manaMove" : "manaMovePlan"
  {alerts: [authoredAlert(key, ~options={values: dict{"next": hole == Some("E") ? "W" : "E"}})]}
}

let netherworldNearFar_postRun = ({event, state}: context): decision<state> =>
  switch state.mutation->Null.toOption {
  | None => Rules.insufficient
  | Some(mutation) =>
    let key =
      "manaNetherworld" ++
      Fight.mutationKey(mutation) ++ (event.abilityId == "B52B" ? "Near" : "Far")
    {alerts: [authoredAlert(key, ~options={speechKey: key ++ "Speech"})]}
  }

let rules = [
  manaSpheres_rule,
  bindAbility({
    id: "black-hole-shapes",
    eventKind: ActionEffect,
    match: {abilityId: One("B4FD"), source: "Mana Sphere"},
    delayMs: Fixed(200.0),
    suppressMs: Fixed(9999000.0),
    postRun: blackHoleShapes_postRun,
  }),
  bindAbility({
    id: "first-black-hole",
    eventKind: ActionEffect,
    match: {abilityId: One("B507"), source: "Lindwurm"},
    suppressMs: Fixed(9999000.0),
    postRun: firstBlackHole_postRun,
  }),
  bindAbility({
    id: "blood-wakening-followup",
    eventKind: ActionEffect,
    match: {abilityId: Many(["B501", "B502", "B503", "B504"]), source: "Lindwurm"},
    suppressMs: Fixed(9999000.0),
    postRun: bloodWakeningFollowup_postRun,
  }),
  bindAbility({
    id: "netherworld-near-far",
    eventKind: StartsUsing,
    match: {abilityId: Many(["B52B", "B52C"]), source: "Lindwurm"},
    postRun: netherworldNearFar_postRun,
  }),
]
