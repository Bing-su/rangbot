open EncounterDefinition
module Fight = AloaloCriterionState
module Input = CombatContext
module Evidence = AloaloCriterionEvidence
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context

let source = "Statice"
let center: Compass.point = {x: -200.0, y: 0.0}
let dartEffect: effectMatch = {effectId: One("E9E")}
let dartboardColors = ["avoidBlue", "avoidRed", "avoidYellow"]
let missiles: tetherMatch = {source: "Surprising Missile", id: One("0011")}
let claws: tetherMatch = {source: "Surprising Claw", id: One("0011")}
let dartboardTether: markerMatch = {markerId: One("0061")}
type colorAlert = {messageKey: string, durationMs: float, severity: severity}
external rawColorAlert: colorAlert => authoredAlert = "%identity"

let hasMember = (members: array<Fight.member>, world: Input.world) =>
  members->Array.some(member => world.player.matches(member.id))
let partner = (members: array<Fight.member>, world: Input.world) =>
  members
  ->Array.find(member => !world.player.matches(member.id))
  ->Option.mapOr("???", member => member.name)

let dartWarnings = (darts, world) => {
  if !hasMember(darts, world) {
    darts->Array.length == 3 ? [authoredAlert("noDartOnYou")] : []
  } else {
    let marked = authoredAlert("dartOnYou")
    switch Evidence.unmarkedParty(world, darts) {
    | [flex] => [
        marked,
        silentAlert("dartFlex", {severity: Info, values: dict{"player": flex.name}}),
      ]
    | _ => [marked]
    }
  }
}
let dartPair = (darts, world) =>
  if darts->Array.length != 2 {
    []
  } else if hasMember(darts, world) {
    [
      authoredAlert(
        "dartWithPartner",
        ~options={durationMs: 6000.0, values: dict{"player": partner(darts, world)}},
      ),
    ]
  } else {
    [authoredAlert("noDartOnYou", ~options={durationMs: 6000.0})]
  }
let tetherWarning = (tethers, world) => {
  if tethers->Array.length != 2 {
    []
  } else {
    let tethered = hasMember(tethers, world)
    let candidates = tethered ? tethers : Evidence.unmarkedParty(world, tethers)
    let key = tethered ? "dartboardTether" : "dartboardStack"
    [authoredAlert(key, ~options={values: dict{"player": partner(candidates, world)}})]
  }
}

let bullsEyeCollect_updateState = ({state, event}: context) => {
  ...state,
  statice: {
    ...state.statice,
    darts: Evidence.addMember(state.statice.darts, event.targetId, event.target),
  },
}
let bullsEye_condition = ({state}: context) => !state.statice.pinwheeling
let bullsEye_delayMs = ({state}: context) => state.statice.darts->Array.length == 3 ? 0.0 : 500.0
let bullsEye_postRun = ({state, world}: context): decision<state> =>
  if state.statice.darts->Array.length == 0 {
    {}
  } else {
    {
      state: {...state, statice: {...state.statice, darts: []}},
      alerts: dartWarnings(state.statice.darts, world),
    }
  }

let collectLink = (select, update) =>
  ({state, event}: context) => {
    let statice = state.statice
    let links = Evidence.addMember(select(statice), event.targetId, event.target)
    {...state, statice: update(statice, links)}
  }
let linkDelay = select =>
  ({state}: context) => select(state.statice)->Array.length == 2 ? 0.0 : 500.0
let warnLink = (key, select, update) =>
  ({state, world}: context): decision<state> => {
    let links = select(state.statice)
    let onYou = links->Array.length == 2 && hasMember(links, world)
    {
      state: {...state, statice: update(state.statice, [])},
      alerts: onYou ? [authoredAlert(key, ~options={durationMs: 7000.0})] : [],
    }
  }
let missileLinks = (statice: Fight.statice) => statice.missiles
let withMissiles = (statice: Fight.statice, missiles) => {...statice, missiles}
let clawLinks = (statice: Fight.statice) => statice.claws
let withClaws = (statice: Fight.statice, claws) => {...statice, claws}
let missileCollect_updateState = collectLink(missileLinks, withMissiles)
let missileTether_delayMs = linkDelay(missileLinks)
let missileTether_postRun = warnLink("missileSpread", missileLinks, withMissiles)
let clawCollect_updateState = collectLink(clawLinks, withClaws)
let clawTether_delayMs = linkDelay(clawLinks)
let clawTether_postRun = warnLink("dodgeClawThenStack", clawLinks, withClaws)

let pinwheelingDartboard_updateState = ({state}: context) => {
  ...state,
  statice: {...state.statice, pinwheeling: true},
}
let dartboardColor_postRun = ({state, event, world}: context): decision<state> => {
  let alerts = dartPair(state.statice.darts, world)
  let color =
    Input.point(event.x, event.y)
    ->Option.flatMap(Compass.bearingRadians(center, _))
    ->Option.flatMap(bearing => {
      let wedge = Float.toInt(Compass.floor(bearing *. 6.0 /. Compass.pi))
      dartboardColors->Array.get(mod(wedge, 3))
    })
  let alerts = switch color {
  | None => alerts
  | Some(messageKey) =>
    alerts->Array.concat([rawColorAlert({messageKey, durationMs: 6000.0, severity: Info})])
  }
  {alerts: alerts}
}
let dartboardTetherCollect_condition = ({state}: context) => state.statice.pinwheeling
let dartboardTetherCollect_updateState = ({state, event}: context) => {
  ...state,
  statice: {
    ...state.statice,
    tethers: Evidence.addMember(state.statice.tethers, event.targetId, event.target),
  },
}
let dartboardTether_condition = dartboardTetherCollect_condition
let dartboardTether_delayMs = ({state}: context) =>
  state.statice.tethers->Array.length == 2 ? 0.0 : 500.0
let dartboardTether_postRun = ({state, world}: context): decision<state> => {
  state: {...state, statice: {...state.statice, tethers: []}},
  alerts: tetherWarning(state.statice.tethers, world),
}

let rules = (idFor: CriterionActions.idFor) => [
  bindEffect({
    id: "bulls-eye-collect",
    eventKind: GainsEffect,
    match: dartEffect,
    updateState: bullsEyeCollect_updateState,
  }),
  bindEffect({
    id: "bulls-eye",
    eventKind: GainsEffect,
    match: dartEffect,
    delayMs: Computed(bullsEye_delayMs),
    condition: bullsEye_condition,
    postRun: bullsEye_postRun,
  }),
  bindTether({
    id: "missile-collect",
    eventKind: Tether,
    match: missiles,
    updateState: missileCollect_updateState,
  }),
  bindTether({
    id: "missile-tether",
    eventKind: Tether,
    match: missiles,
    delayMs: Computed(missileTether_delayMs),
    postRun: missileTether_postRun,
  }),
  bindTether({
    id: "claw-collect",
    eventKind: Tether,
    match: claws,
    updateState: clawCollect_updateState,
  }),
  bindTether({
    id: "claw-tether",
    eventKind: Tether,
    match: claws,
    delayMs: Computed(clawTether_delayMs),
    postRun: clawTether_postRun,
  }),
  bindEffect({
    id: "burning-chains",
    eventKind: GainsEffect,
    match: {effectId: One("301")},
    condition: Input.isYou,
    alert: authoredAlert("breakChains", ~options={severity: Info}),
  }),
  bindAbility({
    id: "pinwheeling-dartboard",
    eventKind: StartsUsing,
    match: {abilityId: One(idFor("8CBC")), source},
    updateState: pinwheelingDartboard_updateState,
  }),
  bindCombatant({
    id: "dartboard-color",
    eventKind: AddedCombatant,
    match: {npcNameId: One("12507")},
    postRun: dartboardColor_postRun,
  }),
  bindMarker({
    id: "dartboard-tether-collect",
    eventKind: HeadMarker,
    match: dartboardTether,
    condition: dartboardTetherCollect_condition,
    updateState: dartboardTetherCollect_updateState,
  }),
  bindMarker({
    id: "dartboard-tether",
    eventKind: HeadMarker,
    match: dartboardTether,
    condition: dartboardTether_condition,
    delayMs: Computed(dartboardTether_delayMs),
    postRun: dartboardTether_postRun,
  }),
]
