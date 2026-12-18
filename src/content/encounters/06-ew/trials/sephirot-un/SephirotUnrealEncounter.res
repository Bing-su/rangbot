open EncounterDefinition
module Window = PersonalTargetWindow

type statusIdentity = {effectId: string, sourceId: string, targetId: string}
type state = {
  pastOpening: bool,
  mainTankId: Null.t<string>,
  force: Null.t<statusIdentity>,
  towerActions: array<string>,
  shaker: Null.t<Window.window>,
}
type actor = {id: option<string>, matches: string => bool}
type player = {id: option<string>, matches: string => bool, role: unit => option<string>}
type statusEvidence = {kind: string}
type world = {
  player: player,
  actor: string => actor,
  statusEffect: statusIdentity => statusEvidence,
}
type stateContext = {state: state}
type worldContext = {state: state, world: world}
type namedCast = {sourceId: string, targetId: string}
type namedCastContext = {state: state, event: namedCast, world: world}
type marker = {markerId: string, targetId: string}
type markerContext = {state: state, event: marker, world: world, nowMs: float}
type ability = {abilityId: string}
type abilityContext = {state: state, event: ability, world: world}
type effect = {effectId: string, sourceId: string, targetId: string, effect: string}
type effectContext = {state: state, event: effect, world: world}
type executionContext = {state: state, event: ActionExecutions.fields, world: world}
external asTargetWorld: world => targetWorld = "%identity"

let source = "Sephirot"
let cast = castFrom(source)
let info = {severity: Info}
let alarm = {severity: Alarm}
let forceMight = "3ED"
let forceMagic = "3EE"
let ratzonColors = matchMarkers([("0046", "greenSpread"), ("0047", "purpleSpread")])
let yesodPillarCues = ["final/sephirot/yesod-11013", "final/sephirot/yesod-12986"]
let shakerTiming: Window.timing = {collectMs: 500.0, suppressMs: 1000.0}

let currentForce = (state, world) =>
  state.force
  ->Null.toOption
  ->Option.flatMap(status =>
    world.player.matches(status.targetId) && world.statusEffect(status).kind == "active"
      ? Some(status.effectId)
      : None
  )

let fiendishRage = ({state, world}: worldContext): decision<state> => {
  let message = switch (state.mainTankId->Null.toOption, world.player.id) {
  | (Some(tank), Some(_)) => world.player.matches(tank) ? "dontStack" : "groupStacks"
  | _ => "checkStack"
  }
  {alerts: [authoredAlert(message)]}
}

let compareSides = ({event, state, world}: abilityContext): decision<state> => {
  let message = switch currentForce(state, world) {
  | None => "global.aoe"
  | Some(force) =>
    let mightOnLeft = event.abilityId == "76A5"
    (force == forceMight) == mightOnLeft ? "global.goLeft" : "global.goRight"
  }
  {state: {...state, pastOpening: true}, alerts: [authoredAlert(message)]}
}

let observeBuster = ({event, state, world}: namedCastContext) =>
  switch state.mainTankId->Null.toOption {
  | None => state
  | Some(mainTankId) if !world.actor(event.sourceId).matches(event.targetId) =>
    let target = world.actor(event.targetId)

    // A conflicting buster target invalidates an earlier auto even without a new auto.
    if target.id->Option.isSome && !target.matches(mainTankId) {
      {...state, mainTankId: Null.null}
    } else {
      state
    }
  | _ => state
  }

let towerWarning = ({state, event, world}: executionContext): decision<state> => {
  let force = currentForce(state, world)
  let role = world.player.role()
  let message = if force == Some(forceMight) || (force == None && role == Some("tank")) {
    "getTower"
  } else if force == None && role == None {
    "checkTower"
  } else {
    "avoidTower"
  }
  let actions = state.towerActions->Array.concat([ActionExecutions.actionExecutionKey(event)])
  {
    state: {...state, pastOpening: true, towerActions: actions},
    alerts: [authoredAlert(message)],
  }
}

let personal = (targetId, world) =>
  isTarget({event: {targetId: targetId}, world: asTargetWorld(world)})
let inOpening = ({state}: stateContext) => !state.pastOpening
let leaveOpening = ({state}: stateContext) => {...state, pastOpening: true}

let cue = (id, events, alert, ~beforeMs=?, ~suppressMs=?) =>
  bindTimelineCue({
    id,
    on: {kind: TimelineCue, eventId: Many(events), ?beforeMs, ?suppressMs},
    alert,
  })

let encounter = define({
  id: "ew-trial-sephirot-un",
  zoneId: Zone("442"),
  initialState: () => {
    pastOpening: false,
    mainTankId: Null.null,
    force: Null.null,
    towerActions: [],
    shaker: Null.null,
  },
  triggers: [
    cue(
      "tiferet",
      [
        "opening/sephirot/tiferet-112",
        "opening/sephirot/tiferet-174",
        "opening/sephirot/tiferet-297",
        "opening/sephirot/tiferet-492",
        "opening/sephirot/tiferet-533",
        "opening/sephirot/tiferet-709",
        "opening/sephirot/tiferet-855",
        "opening/sephirot/tiferet-896",
        "opening/sephirot/tiferet-1060",
        "opening/sephirot/tiferet-1255",
        "opening/sephirot/tiferet-1296",
        "opening/sephirot/tiferet-1472",
        "opening/sephirot/tiferet-1618",
        "opening/sephirot/tiferet-1659",
        "opening/sephirot/tiferet-1823",
        "opening/sephirot/tiferet-2018",
        "opening/sephirot/tiferet-2059",
      ],
      authoredAlert("global.aoe", ~options=info),
      ~beforeMs=4000.0,
      ~suppressMs=5000.0,
    ),
    cue(
      "triple-trial",
      [
        "opening/sephirot/triple-trial-71",
        "opening/sephirot/triple-trial-216",
        "opening/sephirot/triple-trial-616",
        "opening/sephirot/triple-trial-979",
        "opening/sephirot/triple-trial-1379",
        "opening/sephirot/triple-trial-1742",
      ],
      tankCleaveCue(),
      ~beforeMs=4000.0,
    ),
    cue(
      "ein-sof-rage",
      [
        "opening/sephirot/ein-sof-4-puddles-256",
        "opening/sephirot/ein-sof-4-puddles-1019",
        "opening/sephirot/ein-sof-4-puddles-1782",
      ],
      authoredAlert("safeQuadrant", ~options=info),
    ),
    cue(
      "ein-sof-ratzon",
      ["opening/sephirot/ein-sof-1-puddle-677", "opening/sephirot/ein-sof-1-puddle-1440"],
      authoredAlert("baitTowardPuddle"),
    ),
    cue(
      "bait-yesod",
      [
        "final/sephirot/yesod-10132",
        "final/sephirot/yesod-10701",
        "final/sephirot/yesod-11297",
        "final/sephirot/yesod-11665",
        "final/sephirot/yesod-11858",
        "final/sephirot/yesod-12104",
        "final/sephirot/yesod-12674",
        "final/sephirot/yesod-13270",
        "final/sephirot/yesod-13638",
        "final/sephirot/yesod-13829",
      ],
      authoredAlert("baitYesod"),
      ~beforeMs=6000.0,
    ),
    cue("bait-yesod-inside", yesodPillarCues, authoredAlert("baitYesodInside"), ~beforeMs=6000.0),
    bindNameToggle({
      id: "sephirot-hides",
      eventKind: NameToggle,
      match: {name: source, toggle: One("00")},
      updateState: leaveOpening,
    }),
    bindAbility({
      id: "observe-final",
      eventKind: ActionEffect,
      match: {abilityId: Many(["769E", "76AB", "76A3", "76B4"]), source},
      condition: inOpening,
      updateState: leaveOpening,
    }),
    bindAbility({
      id: "main-tank",
      eventKind: ActionEffect,
      match: {abilityId: One("368"), source},
      condition: ({state}: namedCastContext) => !state.pastOpening,
      updateState: ({state, event, world}: namedCastContext) =>
        switch world.actor(event.targetId).id {
        | Some(id) => {...state, mainTankId: Null.make(id)}
        | None => state
        },
    }),
    bindAbility({
      id: "chesed-buster",
      eventKind: StartsUsing,
      match: {abilityId: One("7694"), source},
      updateState: observeBuster,
      response: tankBuster({}),
    }),
    cast("ein", One("7696"), getBehind()),
    bindMarker({
      id: "ratzon-spread",
      eventKind: HeadMarker,
      match: {markerId: Many(ratzonColors.keys)},
      condition: ({event, world}: markerContext) => personal(event.targetId, world),
      postRun: ({event}: markerContext) =>
        switch ratzonColors.get(event.markerId) {
        | Some(color) => {alerts: [authoredAlert(color, ~options=info)]}
        | None => {}
        },
    }),
    bindMarker({
      id: "fiendish-rage",
      eventKind: HeadMarker,
      match: {markerId: One("0048")},
      condition: ({state}: worldContext) => !state.pastOpening,
      suppressMs: Fixed(10000.0),
      postRun: fiendishRage,
    }),
    cast("daat-spread", One("769F"), spread()),
    cast("malkuth", One("76AF"), knockback()),
    bindAbility({
      id: "yesod-move",
      eventKind: StartsUsing,
      match: {abilityId: One("76AB"), source},
      suppressMs: Fixed(2000.0),
      postRun: ({state}: stateContext) => {
        state: {...state, pastOpening: true},
        alerts: [authoredAlert("global.moveAway", ~options=alarm)],
      },
    }),
    bindEffect({
      id: "force-gain",
      eventKind: GainsEffect,
      match: {effectId: Many([forceMight, forceMagic])},
      condition: ({event, world}: effectContext) => personal(event.targetId, world),
      postRun: ({event, state}: effectContext) => {
        let {effectId, sourceId, targetId} = event
        let color = effectId == forceMight ? "forceMight" : "forceMagic"
        {
          state: {...state, pastOpening: true, force: Null.make({effectId, sourceId, targetId})},
          alerts: [authoredAlert(color, ~options={values: dict{"force": event.effect}})],
        }
      },
    }),
    bindAbility({
      id: "force-sides",
      eventKind: StartsUsing,
      match: {abilityId: Many(["76A5", "76A6"]), source},
      postRun: compareSides,
    }),
    bindAbility({
      id: "fiendish-wail",
      eventKind: ActionEffect,
      match: {abilityId: One("76A2"), source},
      condition: ({event, state}: executionContext) =>
        !(state.towerActions->Array.includes(ActionExecutions.actionExecutionKey(event))),
      postRun: towerWarning,
    }),
    bindTether({
      id: "daat-tethers",
      eventKind: Tether,
      match: {id: One("0030")},
      suppressMs: Fixed(30000.0),
      postRun: ({state, world}: worldContext) => {
        let message = currentForce(state, world) == Some(forceMagic) ? "tetherMagic" : "tetherMight"
        {alerts: [authoredAlert(message)]}
      },
    }),
    bindMarker({
      id: "earth-shaker-collect",
      eventKind: HeadMarker,
      match: {markerId: One("0028")},
      updateState: ({state, world, event, nowMs}: markerContext) => {
        let onSelf = personal(event.targetId, world)
        let shaker = Window.collect(state.shaker, nowMs, onSelf, shakerTiming)->Null.make
        shaker === state.shaker ? state : {...state, pastOpening: true, shaker}
      },
    }),
    bindMarker({
      id: "earth-shaker",
      eventKind: HeadMarker,
      match: {markerId: One("0028")},
      delayMs: Fixed(shakerTiming.collectMs),
      suppressMs: Fixed(shakerTiming.suppressMs),
      postRun: ({event, state, world}: markerContext) => {
        let message = if state.shaker->Null.mapOr(false, shaker => shaker.onSelf) {
          "shakerTarget"
        } else if world.player.id->Option.isNone || world.actor(event.targetId).id->Option.isNone {
          "checkShaker"
        } else {
          "shakerAvoid"
        }
        {alerts: [authoredAlert(message)]}
      },
    }),
    onCast(
      "revelation",
      {abilityId: One("7680"), source: "Storm of Words"},
      callout("killStorm", ~options=alarm),
    ),
    bindMarker({
      id: "ascension",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      alert: authoredAlert("global.stackMarker"),
    }),
  ],
})
