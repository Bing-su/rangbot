open EncounterDefinition
type state = ProtoCarbuncleState.state
type victim = ProtoCarbuncleState.victim
let source = ProtoCarbuncleState.source
let initialState = ProtoCarbuncleState.initialState

type event = {sourceId: string, source: string, targetId: string, target: string}
type player = {matches: string => bool, isRole: string => bool}
type world = {player: player}
type context = {state: state, event: event, world: world}

let victim = (id, name): Null.t<victim> =>
  Null.make({ProtoCarbuncleState.id, name: name == "" ? "???" : name})
let recordBossTarget = ({state, event}: context) => {
  ...state,
  victim: victim(event.targetId, event.target),
}
let provoke = ({state, event}: context) => {...state, victim: victim(event.sourceId, event.source)}

let targeted = (world: world, target: option<victim>) =>
  world.player.matches(target->Option.mapOr("", victim => victim.id))

let mass = ({state, world}: context): decision<state> => {
  let target = state.victim->Null.toOption
  if targeted(world, target) {
    {alerts: [authoredAlert("global.tankBusterOnYou")]}
  } else if world.player.isRole("tank") {
    {alerts: [authoredAlert("global.tankSwap", ~options={severity: Alarm})]}
  } else {
    let name = target->Option.mapOr("???", victim => victim.name)
    {alerts: [authoredAlert("global.tankBusterOnPlayer", ~options={values: dict{"player": name}})]}
  }
}

let toxicCrunch = ({state, world}: context): decision<state> => {
  let self = targeted(world, state.victim->Null.toOption)
  if !self && world.player.isRole("tank") {
    {}
  } else {
    let key = self ? "global.tankBusterOnYou" : "global.tankBuster"
    {alerts: [authoredAlert(key, ~options={severity: Info})]}
  }
}

let resetClaws = ({state}: context) => {...state, clawHitCount: 0}
let stillRaging = ({state}: context) => state.clawHitCount < 6
let ragingClaw = ({state}: context): decision<state> => {
  let clawHitCount = state.clawHitCount + 1
  let alerts = clawHitCount == 6 ? [authoredAlert("moveFront", ~options={severity: Info})] : []
  {state: {...state, clawHitCount}, alerts}
}

let rules = [
  bindAbility({
    id: "record-boss-target",
    eventKind: ActionEffect,
    match: {abilityId: One("7A0E"), source},
    updateState: recordBossTarget,
  }),
  bindAbility({
    id: "provoke",
    eventKind: ActionEffect,
    match: {abilityId: One("1D6D"), target: source},
    updateState: provoke,
  }),
  onCast("raidwide", {abilityId: Many(["7720", "76F3"]), source}, aoe()),
  bindAbility({
    id: "venomous-mass",
    eventKind: StartsUsing,
    match: {abilityId: One("771D"), source},
    postRun: mass,
  }),
  bindAbility({
    id: "toxic-crunch",
    eventKind: StartsUsing,
    match: {abilityId: One("784A"), source},
    postRun: toxicCrunch,
  }),
  bindAbility({
    id: "double-rush",
    eventKind: StartsUsing,
    match: {abilityId: One("771B"), source},
    delayMs: Fixed(3000.0),
    response: knockback(),
  }),
  onCast(
    "venom-squall",
    {abilityId: One("7716"), source},
    callout("squall", ~options={durationMs: 5000.0}),
  ),
  onCast(
    "venom-surge",
    {abilityId: One("7717"), source},
    callout("surge", ~options={durationMs: 5000.0}),
  ),
  onCast(
    "venom-pool",
    {abilityId: One("79E2"), source},
    callout("topazGroups", ~options={severity: Info}),
  ),
  onCast(
    "tail-to-claw",
    {abilityId: One("7712"), source},
    callout("frontThenBack", ~options={durationMs: 5000.0}),
  ),
  bindExecution({
    id: "raging-tail",
    eventKind: ActionExecution,
    match: {abilityId: One("7A0C"), source},
    alert: authoredAlert("moveBehind", ~options={severity: Info}),
  }),
  bindAbility({
    id: "claw-to-tail",
    eventKind: StartsUsing,
    match: {abilityId: One("770E"), source},
    updateState: resetClaws,
    alert: authoredAlert("backThenFront", ~options={durationMs: 5000.0}),
  }),
  bindExecution({
    id: "raging-claw-move",
    eventKind: ActionExecution,
    match: {abilityId: One("7710"), source},
    condition: stillRaging,
    postRun: ragingClaw,
  }),
  onCast("searing-ray", {abilityId: Many(["76D7", "76F7"]), source}, callout("global.goFront")),
  onCast("raging-claw", {abilityId: One("76FA"), source}, getBehind()),
]->Array.concat(ProtoCarbuncleTopaz.rules)

let encounter = define({
  id: "ew-raid-p5s",
  zoneId: Zone("43A"),
  initialState,
  triggers: rules,
})
