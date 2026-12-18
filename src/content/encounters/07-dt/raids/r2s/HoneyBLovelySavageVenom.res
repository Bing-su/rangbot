open EncounterDefinition
module Fight = HoneyBLovelySavageState
type state = Fight.state
type context = Fight.context
type target = Fight.target

let poisonMessage = (state: state, exploding) =>
  switch state.poison->Null.toOption {
  | None => "defamations"
  | Some(poison) => poison == exploding ? "defamationOnYou" : "avoidDefamations"
  }

let rememberPoison = ({event, state}: context) => {
  ...state,
  poison: Null.make(event.durationMs > 30000.0 ? "long" : "short"),
}
let warnPoison = exploding =>
  ({state}: context): decision<state> => {
    alerts: [authoredAlert(poisonMessage(state, exploding), ~options={durationMs: 6000.0})],
  }

// Towers follow the opposite duration group's explosion.
let towerDelay = ({event}: context) => event.durationMs > 30000.0 ? 26000.0 : 46000.0
let venomDelay = ({event}: context) => ReactionTiming.remaining(event.durationMs, 10000.0)
let venomOrder = duration => [12000.0, 28000.0, 44000.0, 62000.0]->Array.indexOf(duration)
let isAlpha = (event: Fight.event) => event.effectId == "F5C"

let rememberVenom = ({event, state}: context): decision<state> => {
  let order = venomOrder(event.durationMs)
  if order == -1 {
    {diagnostic: InsufficientEvidence}
  } else {
    let alpha = isAlpha(event)
    let target: target = {id: event.targetId, name: event.target}
    let previous = alpha ? state.venom.alpha : state.venom.beta
    let players =
      previous->Array.mapWithIndex((player, index) => index == order ? Null.make(target) : player)
    let venom = alpha ? {...state.venom, alpha: players} : {...state.venom, beta: players}
    {state: {...state, venom}}
  }
}
let playerAt = (players: array<Null.t<target>>, index) =>
  players->Array.get(index)->Option.flatMap(Null.toOption)
let nameOf = (player: option<target>) => player->Option.mapOr("???", player => player.name)
let warnPlayer = ({event, state}: context): decision<state> => {
  let partners = isAlpha(event) ? state.venom.beta : state.venom.alpha
  let player = nameOf(playerAt(partners, venomOrder(event.durationMs)))
  {alerts: [authoredAlert("mergePlayer", ~options={values: dict{"player": player}})]}
}
let warnOthers = ({event, state, world}: context): decision<state> => {
  let order = venomOrder(event.durationMs)
  if order == -1 {
    {diagnostic: InsufficientEvidence}
  } else {
    let alpha = playerAt(state.venom.alpha, order)
    let beta = playerAt(state.venom.beta, order)
    let idOf = (target: option<target>) => target->Option.map(member => member.id)
    if world.player.matches(idOf(alpha)) || world.player.matches(idOf(beta)) {
      {}
    } else {
      {
        alerts: [
          authoredAlert(
            "mergeOthers",
            ~options={severity: Info, values: dict{"alpha": nameOf(alpha), "beta": nameOf(beta)}},
          ),
        ],
      }
    }
  }
}

let rules = [
  bindEffect({
    id: "poison-tracker",
    eventKind: GainsEffect,
    match: {effectId: One("F5E")},
    condition: Fight.personal,
    updateState: rememberPoison,
  }),
  bindEffect({
    id: "poison-first",
    eventKind: GainsEffect,
    match: {effectId: One("F5E")},
    delayMs: Fixed(20000.0),
    suppressMs: Fixed(1000.0),
    postRun: warnPoison("short"),
  }),
  bindEffect({
    id: "poison-second",
    eventKind: GainsEffect,
    match: {effectId: One("F5E")},
    delayMs: Fixed(40000.0),
    suppressMs: Fixed(1000.0),
    postRun: warnPoison("long"),
  }),
  bindEffect({
    id: "poison-towers",
    eventKind: GainsEffect,
    match: {effectId: One("F5E")},
    condition: Fight.personal,
    delayMs: Computed(towerDelay),
    alert: authoredAlert("global.getTowers"),
  }),
  bindEffect({
    id: "beeloved-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(["F5C", "F5D"])},
    postRun: rememberVenom,
  }),
  bindEffect({
    id: "beeloved-player",
    eventKind: GainsEffect,
    match: {effectId: Many(["F5C", "F5D"])},
    condition: Fight.personal,
    delayMs: Computed(venomDelay),
    postRun: warnPlayer,
  }),
  bindEffect({
    id: "beeloved-others",
    eventKind: GainsEffect,
    match: {effectId: One("F5C")},
    delayMs: Computed(venomDelay),
    postRun: warnOthers,
  }),
]
