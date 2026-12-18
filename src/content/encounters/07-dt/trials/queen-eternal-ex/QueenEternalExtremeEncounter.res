open EncounterDefinition
module Data = QueenEternalExtremeState
module Positions = QueenEternalExtremePositions

type effect = {targetId: string, effectId: string}
type effectContext = {state: Data.state, world: targetWorld, event: effect}
type personalContext = {...targetContext, state: Data.state}
type personal = {matches: string => bool}
type world = {player: personal}
type tether = {sourceId: string}
type tetherContext = {state: Data.state, world: world, event: tether}

let boss = Data.boss
let info = {severity: Info}
let initialState = Data.initialState
let phases = matchAbility([
  ("A019", Data.Wind),
  ("A01A", Data.Earth),
  ("A01B", Data.Ice),
  ("A01C", Data.P1),
  ("A04B", Data.P2),
  ("A04D", Data.P2),
])
let slots = matchLocations([
  ("09", Data.WindElement),
  ("0A", Data.EarthElement),
  ("0B", Data.IceElement),
])

let observePhase = ({state, event}: Data.castContext) =>
  switch phases.get(event.abilityId) {
  | Some(phase) if phase != state.phase =>
    switch phase {
    | Wind => {...state, phase, windKnockback: Null.null}
    | Earth => {...state, phase, gravity: Tower}
    | _ => {...state, phase}
    }
  | _ => state
  }

let phaseRule = CastActionGroup.bind({
  id: "phase",
  eventGroup: "phase",
  match: {source: boss},
  events: {
    cast: {match: {abilityId: Many(["A019", "A01A", "A01B", "A01C"])}, updateState: observePhase},
    effect: {match: {abilityId: Many(phases.keys)}, updateState: observePhase},
  },
})

let aethertithe = [
  ("04000100", "groupsMiddleEast"),
  ("08000100", "groupsWestEast"),
  ("10000100", "groupsWestMiddle"),
]->Array.map(((flags, key)) =>
  bindMapEffect({
    id: "aethertithe-" ++ flags,
    eventKind: MapEffect,
    match: {flags: One(flags), location: One("00")},
    alert: authoredAlert(key, ~options=info),
  })
)

let canWarnForce = ({state}: Data.castContext) => state.phase != Wind && state.phase != P2
let warnForce = ({event}: Data.castContext): decision<Data.state> => {
  let key = event.abilityId == "A01E" ? "global.rightThenLeft" : "global.leftThenRight"
  {alerts: [authoredAlert(key)]}
}

let forYou = ({event, world}: effectContext) => isTarget({event: {targetId: event.targetId}, world})
let trackKnockback = ({state, event}: effectContext) => {
  ...state,
  windKnockback: Null.make(event.effectId == "105E" ? Data.Right : Data.Left),
}
let isWind = ({state}: Data.castContext) => state.phase == Wind
let warnWindForce = ({state, event}: Data.castContext): decision<Data.state> => {
  let sequence = event.abilityId == "A01E" ? "rightLeft" : "leftRight"
  let knockback = state.windKnockback->Null.mapOr("unknown", Data.sideKey)
  {
    alerts: [
      authoredAlert(
        "windForce",
        ~options={
          ...info,
          durationMs: 13300.0,
          values: dict{"sequence": sequence, "knockback": knockback},
        },
      ),
    ],
  }
}

let personalTarget = ({event, world}: personalContext) => isTarget({event, world})
let pillar = ({state}: personalContext) => {...state, gravity: Spread}
let personalRay = ({event, world}: tetherContext) => world.player.matches(event.sourceId)
let ray = ({state}: tetherContext) => {...state, gravity: Cone}
let towers = ({state}: Data.context): decision<Data.state> =>
  state.gravity == Tower ? {alerts: [authoredAlert("downSoak", ~options=info)]} : {}

let baitAuthority = ({state}: Data.context) => {...state, authoritySpread: false}
let authorityPersonal = ({state}: personalContext) => {...state, authoritySpread: true}
let announceAuthority = ({state}: Data.context): decision<Data.state> => {
  let key = state.authoritySpread ? "flareThenDorito" : "stackThenDorito"
  {alerts: [authoredAlert(key, ~options=info)]}
}

let trackPlatforms = ({event, state}: Data.mapContext) =>
  switch slots.get(event.location) {
  | Some(platform) if event.flags == "00020001" => {...state, clockwise: Null.make(platform)}
  | Some(platform) => {...state, counterclockwise: Null.make(platform)}
  | None => state
  }
let announcePlatform = ({event, state}: Data.mapContext): decision<Data.state> => {
  let platform = event.flags == "08000400" ? state.clockwise : state.counterclockwise
  let name = platform->Null.mapOr("unknown", Data.elementKey)
  {
    alerts: [
      authoredAlert("platformThenSpread", ~options={...info, values: dict{"platform": name}}),
    ],
  }
}

let rules =
  [
    phaseRule,
    bindAbility({
      id: "legitimate-force",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A01E", "A020"]), source: boss},
      condition: canWarnForce,
      postRun: warnForce,
    }),
    onCast(
      "raidwide",
      {abilityId: Many(["7692", "A01C", "A04E", "A059", "A05A"]), source: boss},
      aoe(),
    ),
    onCast(
      "prosecution-of-war",
      {abilityId: One("A00A"), source: boss},
      tankBusterSwap(~options={swapWithoutTarget: true}, ()),
    ),
    onCast(
      "shift-raidwide",
      {abilityId: Many(["A019", "A01A", "A01B", "A04F"]), source: boss},
      bigAoe(),
    ),
  ]
  ->Array.concat(aethertithe)
  ->Array.concat([
    bindAbility({
      id: "aeroquell",
      eventKind: StartsUsing,
      match: {abilityId: One("A025"), source: boss},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("global.healerGroups", ~options={severity: Info}),
    }),
    bindEffect({
      id: "wind-knockback-direction",
      eventKind: GainsEffect,
      match: {effectId: Many(["105D", "105E"])},
      condition: forYou,
      updateState: trackKnockback,
    }),
    bindAbility({
      id: "wind-legitimate-force",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A01E", "A020"]), source: boss},
      condition: isWind,
      delayMs: Fixed(500.0),
      postRun: warnWindForce,
    }),
    onCast("divide-and-conquer", {abilityId: One("A017"), source: boss}, spread()),
    bindAbility({
      id: "earth-up",
      eventKind: ActionEffect,
      match: {abilityId: One("A01A")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("up", ~options={severity: Info}),
    }),
    bindAbility({
      id: "earth-first-towers",
      eventKind: ActionEffect,
      match: {abilityId: One("A028")},
      delayMs: Fixed(14300.0),
      alert: authoredAlert("downSoak", ~options={severity: Info}),
    }),
    bindAbility({
      id: "earth-pillar",
      eventKind: StartsUsing,
      match: {abilityId: One("A02C")},
      condition: personalTarget,
      updateState: pillar,
      response: spread(),
    }),
    bindTether({
      id: "earth-ray",
      eventKind: Tether,
      match: {id: One("0011")},
      condition: personalRay,
      updateState: ray,
      alert: authoredAlert("coneOnYou", ~options={severity: Info}),
    }),
    bindAbility({
      id: "earth-empire-towers",
      eventKind: StartsUsing,
      match: {abilityId: One("A02B")},
      delayMs: Fixed(500.0),
      postRun: towers,
    }),
    bindMarker({
      id: "earth-boulder",
      eventKind: HeadMarker,
      match: {markerId: One("022F")},
      suppressMs: Fixed(1000.0),
      response: spread(),
    }),
    bindAbility({
      id: "weighty-blow",
      eventKind: StartsUsing,
      match: {abilityId: One("A033"), source: boss},
      alert: authoredAlert("behindRocks", ~options={severity: Info}),
    }),
    Positions.coronationScan,
    Positions.coronationTether,
    bindAbility({
      id: "authority-bait",
      eventKind: StartsUsing,
      match: {abilityId: One("A041"), source: boss},
      updateState: baitAuthority,
      alert: authoredAlert("global.baitPuddles", ~options={severity: Info}),
    }),
    bindEffect({
      id: "authority-debuff",
      eventKind: GainsEffect,
      match: {effectId: One("105A")},
      condition: personalTarget,
      updateState: authorityPersonal,
    }),
    bindEffect({
      id: "authority-mechanics",
      eventKind: GainsEffect,
      match: {effectId: One("105A")},
      delayMs: Fixed(1000.0),
      suppressMs: Fixed(1000.0),
      postRun: announceAuthority,
    }),
    bindMarker({
      id: "ice-motion",
      eventKind: HeadMarker,
      match: {markerId: One("022A")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("moveAround", ~options={severity: Info}),
    }),
    Positions.iceTether,
    bindMapEffect({
      id: "radical-shift-platforms",
      eventKind: MapEffect,
      match: {flags: Many(["00200010", "00020001"]), location: Many(["09", "0A", "0B"])},
      updateState: trackPlatforms,
    }),
    bindMapEffect({
      id: "radical-shift-rotation",
      eventKind: MapEffect,
      match: {flags: Many(["08000400", "01000080"]), location: One("0C")},
      postRun: announcePlatform,
    }),
    bindAbility({
      id: "tyrannys-grasp",
      eventKind: StartsUsing,
      match: {abilityId: One("A055"), source: boss},
      alert: authoredAlert("backTankTowers", ~options={severity: Info}),
    }),
  ])

let encounter = define({
  id: "dt-trial-queen-eternal-ex",
  zoneId: Zone("4DB"),
  initialState,
  triggers: rules,
})
