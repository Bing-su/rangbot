open EncounterDefinition
module Data = NecronExtremeState

type player = {id: option<string>, matches: option<string> => bool, isRole: string => bool}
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

let grandCross = ({state, event, world}: playerContext): decision<Data.state> =>
  switch EncounterActors.addDistinctPlayer(state.grandCrossTargets, event.targetId) {
  | None => {}
  | Some(targets) if targets->Array.length < 4 => {state: {...state, grandCrossTargets: targets}}
  | Some(targets) =>
    let next = {...state, grandCrossTargets: []}
    switch world.player.id {
    | None => {state: next, diagnostic: InsufficientEvidence}
    | Some(id) =>
      let key = targets->Array.includes(id) ? "global.spread" : "global.getTowers"
      {state: next, alerts: [authoredAlert(key, ~options=info)]}
    }
  }

let countTower = ({state}: playerContext) => {...state, macabreTowers: state.macabreTowers + 1}
let personal = ({event, world}: playerContext) => world.player.matches(Some(event.targetId))
let needsTower = (context: playerContext) => personal(context) && context.state.macabreTowers < 4
let canSoak = ({state, world}: playerContext) =>
  state.macabreTowers < 2 || !world.player.isRole("tank")

let rules =
  [
    onHeadMarker(
      "blue-shockwave",
      One("0267"),
      callout("global.tankBuster", ~options={severity: Info}),
      ~condition=tankOrShockwaveTarget,
    ),
    onCast("raidwide", {abilityId: Many(["AE06", "AE1F"])}, aoe()),
    onCast(
      "fear-of-death-bait",
      {abilityId: One("AE06")},
      callout("baitHand", ~options={severity: Info}),
      ~delayMs=beforeCastEnds(2000.0),
    ),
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
    onHeadMarker(
      "ends-embrace",
      One("0266"),
      callout("dropHand", ~options={severity: Info}),
      ~condition=isTarget,
    ),
    onCast("large-raidwide", {abilityId: Many(["AE18", "AE24"])}, bigAoe()),
    onActionExecution(
      "grand-cross-bait",
      {abilityId: One("AE18")},
      callout("global.baitPuddles", ~options={severity: Info}),
      ~suppressMs=1000.0,
    ),
    onActionExecution(
      "grand-cross-bait-end",
      {abilityId: One("AE18")},
      callout("baitThenIntercards", ~options={severity: Info}),
      ~delayMs=26500.0,
      ~suppressMs=1000.0,
    ),
    bindExecution({
      id: "grand-cross-reset",
      eventKind: ActionExecution,
      match: {abilityId: Many(["AE18", "AE1C"])},
      updateState: ({state}: Data.context) => {...state, grandCrossTargets: []},
    }),
    bindMarker({
      id: "grand-cross-assignment",
      eventKind: HeadMarker,
      match: {markerId: One("0263")},
      postRun: grandCross,
    }),
    onGainsEffect(
      "cleanse-slow",
      {effectId: One("D88")},
      callout("cleanseSlow", ~options={severity: Info}),
      ~condition=isTarget,
    ),
    onActionEffect(
      "ends-embrace-bait",
      {abilityId: One("AE36")},
      callout("baitThenDodge", ~options={severity: Info}),
      ~condition=isTarget,
    ),
    onCast(
      "mass-macabre",
      {abilityId: One("AE33")},
      callout("towerPreposition", ~options={severity: Info}),
    ),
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
