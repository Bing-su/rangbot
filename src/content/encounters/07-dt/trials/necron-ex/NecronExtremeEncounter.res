open EncounterDefinition
module Data = NecronExtremeState

type player = {matches: option<string> => bool, isRole: string => bool}
type world = {player: player}
type blueMarker = {data0?: string}
type blueContext = {event: blueMarker, world: world}
type playerContext = {state: Data.state, world: world, event: targetEvent}
let initialState = Data.initialState
let info = {severity: Info}

let tankOrShockwaveTarget = ({event, world}: blueContext) =>
  world.player.matches(event.data0) || world.player.isRole("tank")

let coldGrip = ({event}: Data.castContext): decision<Data.state> => {
  let key = event.abilityId == "AE0A" ? "middleThenEast" : "middleThenWest"
  {alerts: [authoredAlert(key, ~options=info)]}
}

let mementoMori = ({state, event}: Data.castContext): decision<Data.state> => {
  let count = state.mementoCasts + 1
  let next = {...state, mementoCasts: count}
  if count == 2 {
    {state: next}
  } else {
    let key = event.abilityId == "AE15" ? "lightWest" : "lightEast"
    {state: next, alerts: [authoredAlert(key, ~options=info)]}
  }
}

let grandCross = ({state, event, world}: playerContext): decision<Data.state> => {
  if state.grandCrossTargets->Array.includes(event.targetId) {
    {}
  } else {
    let targets = state.grandCrossTargets->Array.concat([event.targetId])
    if targets->Array.length < 4 {
      {state: {...state, grandCrossTargets: targets}}
    } else {
      let spread = targets->Array.some(id => world.player.matches(Some(id)))
      let key = spread ? "global.spread" : "global.getTowers"
      {state: {...state, grandCrossTargets: []}, alerts: [authoredAlert(key, ~options=info)]}
    }
  }
}

let countTower = ({state}: playerContext) => {...state, macabreTowers: state.macabreTowers + 1}
let personal = ({event, world}: playerContext) => world.player.matches(Some(event.targetId))
let needsTower = (context: playerContext) => personal(context) && context.state.macabreTowers < 4
let canSoak = ({state, world}: playerContext) =>
  state.macabreTowers < 2 || !world.player.isRole("tank")

let rules =
  [
    bindMarker({
      id: "blue-shockwave",
      eventKind: HeadMarker,
      match: {markerId: One("0267")},
      condition: tankOrShockwaveTarget,
      alert: authoredAlert("global.tankBuster", ~options={severity: Info}),
    }),
    onCast("raidwide", {abilityId: Many(["AE06", "AE1F"])}, aoe()),
    bindAbility({
      id: "fear-of-death-bait",
      eventKind: StartsUsing,
      match: {abilityId: One("AE06")},
      delayMs: Computed(ReactionTiming.beforeCastEnds(2000.0)),
      alert: authoredAlert("baitHand", ~options={severity: Info}),
    }),
    bindAbility({
      id: "cold-grip",
      eventKind: StartsUsing,
      match: {abilityId: Many(["AE09", "AE0A"])},
      postRun: coldGrip,
    }),
    bindAbility({
      id: "memento-mori",
      eventKind: StartsUsing,
      match: {abilityId: Many(["AE15", "AE16"])},
      postRun: mementoMori,
    }),
    bindMarker({
      id: "ends-embrace",
      eventKind: HeadMarker,
      match: {markerId: One("0266")},
      condition: isTarget,
      alert: authoredAlert("dropHand", ~options={severity: Info}),
    }),
    onCast("large-raidwide", {abilityId: Many(["AE18", "AE24"])}, bigAoe()),
    bindAbility({
      id: "grand-cross-bait",
      eventKind: ActionEffect,
      match: {abilityId: One("AE18")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("global.baitPuddles", ~options={severity: Info}),
    }),
    bindAbility({
      id: "grand-cross-bait-end",
      eventKind: ActionEffect,
      match: {abilityId: One("AE18")},
      delayMs: Fixed(26500.0),
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("baitThenIntercards", ~options={severity: Info}),
    }),
    bindMarker({
      id: "grand-cross-assignment",
      eventKind: HeadMarker,
      match: {markerId: One("0263")},
      postRun: grandCross,
    }),
    bindEffect({
      id: "cleanse-slow",
      eventKind: GainsEffect,
      match: {effectId: One("D88")},
      condition: isTarget,
      alert: authoredAlert("cleanseSlow", ~options={severity: Info}),
    }),
    bindAbility({
      id: "ends-embrace-bait",
      eventKind: ActionEffect,
      match: {abilityId: One("AE36")},
      condition: isTarget,
      alert: authoredAlert("baitThenDodge", ~options={severity: Info}),
    }),
    bindAbility({
      id: "mass-macabre",
      eventKind: StartsUsing,
      match: {abilityId: One("AE33")},
      alert: authoredAlert("towerPreposition", ~options={severity: Info}),
    }),
    bindAbility({
      id: "mass-macabre-counter",
      eventKind: ActionEffect,
      match: {abilityId: One("AF13")},
      condition: personal,
      updateState: countTower,
    }),
    bindAbility({
      id: "mass-macabre-next",
      eventKind: ActionEffect,
      match: {abilityId: One("AF13")},
      condition: needsTower,
      delayMs: Fixed(4000.0),
      guard: canSoak,
      alert: authoredAlert("soakNextTower"),
    }),
  ]
  ->Array.concat(NecronExtremeReaping.rules)
  ->Array.concat(NecronExtremeSpecters.rules)

let encounter = define({
  id: "dt-trial-necron-ex",
  zoneId: Zone("510"),
  initialState,
  triggers: rules,
})
