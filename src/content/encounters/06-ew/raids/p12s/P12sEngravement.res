open EncounterDefinition
module Fight = P12sState
module Evidence = PositionEvidence
module Compass = CompassGeometry

type state = Fight.state
type context = Fight.context
type towerResult = {quadrant: string, clockwise: string, edge: string}
type towerCandidate = {actor: Null.t<Evidence.reference>, color: string}
type towerCapture = {clones: array<towerCandidate>}
type towerContext = Fight.captured<towerCapture>

let athena = Fight.athena
let anthropos = "Anthropos"
let tetherIds = ["00E9", "00EA", "00FA", "00FB"]
let towerEffects = ["DFB", "DFC"]
let tiltEffects = ["DF8", "DF9"]
let beamEffects = ["DFD", "DFE"]
let theosEffects = ["DFF", "E00"]
let towerPositionAge: Evidence.options = {maxAgeMs: 2000.0}
let colorOfTower = effectId => effectId == "DFB" ? "light" : "dark"
let crystalColor = id => id == "00E9" || id == "00FA" ? "light" : "dark"

let positions = Map.fromArray([
  ("WNW", {quadrant: "NE", clockwise: "SE", edge: "W"}),
  ("NNW", {quadrant: "SW", clockwise: "SW", edge: "N"}),
  ("NNE", {quadrant: "SE", clockwise: "SW", edge: "N"}),
  ("ENE", {quadrant: "NW", clockwise: "NW", edge: "E"}),
  ("ESE", {quadrant: "SW", clockwise: "NW", edge: "E"}),
  ("SSE", {quadrant: "NE", clockwise: "NE", edge: "S"}),
  ("SSW", {quadrant: "NW", clockwise: "NE", edge: "S"}),
  ("WSW", {quadrant: "SE", clockwise: "SE", edge: "W"}),
])
let assignments = Map.fromArray([
  ("DF8", "lightTilt"),
  ("DF9", "darkTilt"),
  ("DFB", "lightTower"),
  ("DFC", "darkTower"),
  ("DFD", "lightBeam"),
  ("DFE", "darkBeam"),
])
let reminders = Map.fromArray([
  ("DFB", "dropLightTower"),
  ("DFC", "dropDarkTower"),
  ("DFD", "soakDarkTower"),
  ("DFE", "soakLightTower"),
])

let cloneEdge = (point: Evidence.sample) => {
  let x = point.x
  let y = point.y
  if x < 80.0 && y != 100.0 {
    Some(y < 100.0 ? "WNW" : "WSW")
  } else if x > 120.0 && y != 100.0 {
    Some(y < 100.0 ? "ENE" : "ESE")
  } else if y < 80.0 && x != 100.0 {
    Some(x < 100.0 ? "NNW" : "NNE")
  } else if y > 120.0 && x != 100.0 {
    Some(x < 100.0 ? "SSW" : "SSE")
  } else {
    None
  }
}

let findTowers = (context: towerContext, color) =>
  context.capture.clones->Array.filterMap(candidate =>
    candidate.color == color
      ? None
      : Evidence.sample(
          Fight.evidenceWorld(context.world),
          candidate.actor,
          towerPositionAge,
          context.query,
        )
        ->Option.flatMap(cloneEdge)
        ->Option.flatMap(direction => positions->Map.get(direction))
  )

let selectTowers = (towers: array<towerResult>, strategy, dps) =>
  switch towers {
  | [first, second] if strategy == "clockwise" => [first.clockwise, second.clockwise]
  | [first, second] if strategy == "quadrant" => [first.quadrant, second.quadrant]
  | [_, _] =>
    let priority = dps ? ["W", "S", "E"] : ["N", "E", "S"]
    let preferred =
      priority
      ->Array.filterMap(edge => towers->Array.find(tower => tower.edge == edge))
      ->Array.get(0)
    preferred->Option.mapOr([], tower => [tower.quadrant])
  | _ => []
  }

let isFirstTower = ({state, event, world}: towerContext) =>
  state.engrave.round == 1 && world.player.matches(Some(event.targetId))
let captureClones = ({state, world}: towerContext): towerCapture => {
  clones: state.engrave.crystals
  ->Dict.toArray
  ->Array.map(((id, color)) => {actor: world.actor(Some(id)).reference, color}),
}
let requestClones = ({capture, context}: towerContext) =>
  if context.options.engravement1DropTower == "tower" || capture.clones->Array.length != 4 {
    None
  } else {
    let actorIds =
      capture.clones->Array.filterMap(candidate =>
        candidate.actor->Null.toOption->Option.map(actor => actor.id)
      )
    Some(PositionQueryFields.actors({actorIds, maxAgeMs: 1000.0, timeoutMs: 500.0}))
  }

let warnFirstTower = (context: towerContext): decision<state> => {
  let color = colorOfTower(context.event.effectId)
  let strategy = context.context.options.engravement1DropTower
  let durationMs = context.event.durationMs
  let dropColor = () =>
    authoredAlert("dropTowerColor", ~options={durationMs, values: dict{"color": color}})
  let alert = if strategy == "tower" {
    dropColor()
  } else {
    let candidates = findTowers(context, color)
    switch selectTowers(candidates, strategy, context.world.player.isRole("dps")) {
    | [first] =>
      authoredAlert(
        "dropTowerOneSpot",
        ~options={durationMs, values: dict{"color": color, "first": first}},
      )
    | [first, second] =>
      authoredAlert(
        "dropTowerTwoSpots",
        ~options={durationMs, values: dict{"color": color, "first": first, "second": second}},
      )
    | _ => dropColor()
    }
  }
  {alerts: [alert]}
}

let firstTower = bindEffectPosition({
  id: "engravement-one-tower",
  eventKind: GainsEffect,
  match: {effectId: Many(towerEffects)},
  condition: isFirstTower,
  capture: captureClones,
  request: requestClones,
  task: {policy: KeepPending, cancelOn: {triggerId: One("engrave-round")}},
  postRun: warnFirstTower,
})

let advanceRound = ({state}: context) => {
  let next = Fight.newEngrave(state.engrave.round + 1)
  let engrave = state.engrave.round == 0 ? {...next, crystals: state.engrave.crystals} : next
  {...state, engrave}
}
let collectingCrystals = ({state}: context) => state.engrave.round <= 1
let rememberCrystal = ({state, event, world}: context) =>
  switch world.actor(Some(event.sourceId)).id {
  | Some(id) =>
    let crystals = Dict.copy(state.engrave.crystals)
    crystals->Dict.set(id, crystalColor(event.id))
    {...state, engrave: {...state.engrave, crystals}}
  | None => state
  }

let collectingTowers = ({state}: context) => state.engrave.round == 1 || state.engrave.round == 3
let rememberTower = ({state, event, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) =>
    let towers = Dict.copy(state.engrave.towers)
    towers->Dict.set(id, {name: event.target, color: colorOfTower(event.effectId)})
    {...state, engrave: {...state.engrave, towers}}
  | None => state
  }

let personalRound = round =>
  (context: context) => context.state.engrave.round == round && Fight.personal(context)
let warnBeam = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.abilityId == "82F1" ? "lightBeam" : "darkBeam")],
}

let ownTower = (state: state, playerId) =>
  playerId->Option.flatMap(id => state.engrave.towers->Dict.get(id))
let shouldSoak = (context: context) =>
  personalRound(1)(context) &&
  context.world.player.id->Option.isSome &&
  ownTower(context.state, context.world.player.id)->Option.isNone
let warnSoak = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.effectId == "DF8" ? "soakDarkTower" : "soakLightTower")],
}

let rememberAssignment = ({state, event}: context) => {
  ...state,
  engrave2: assignments->Map.get(event.effectId)->Null.fromOption,
}
let remindTower = ({event}: context): decision<state> =>
  switch reminders->Map.get(event.effectId) {
  | Some(key) => {alerts: [authoredAlert(key)]}
  | None => {}
  }

type reminder = EffectReminder.context<state>
let personalReminder = (round, context: reminder) =>
  context.state.engrave.round == round && EffectReminder.isTarget(context)
let currentMark: pendingTask<reminder> = {
  policy: ReplacePending,
  cancelOn: {triggerId: One("engrave-round")},
}
let warnMark = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.effectId == "DFF" ? "crossOnYou" : "saltireOnYou")],
}
let warnDrop = ({event}: reminder): decision<state> => {
  alerts: [authoredAlert(event.effectId == "DFF" ? "dropCross" : "dropSaltire")],
}

let warnTowerOnYou = ({state, world, event}: context): decision<state> => {
  let buddy =
    state.engrave.towers->Dict.toArray->Array.find(((id, _)) => !world.player.matches(Some(id)))
  let partner = buddy->Option.mapOr("???", ((_, tower)) => tower.name)
  {
    alerts: [
      authoredAlert(
        "engravementTowerOnYou",
        ~options={values: dict{"color": colorOfTower(event.effectId), "partner": partner}},
      ),
    ],
  }
}

let firstTowerTarget = (state: state) => state.engrave.towers->Dict.valuesToArray->Array.get(0)
let warnTowersLater = ({state}: context): decision<state> => {
  let color = firstTowerTarget(state)->Option.mapOr("unknown", tower => tower.color)
  {
    alerts: [
      authoredAlert(
        "engravementTowersLater",
        ~options={severity: Info, values: dict{"color": color}},
      ),
    ],
  }
}

let thirdRound = ({state}: context) => state.engrave.round == 3
let rememberTetherSide = ({state, event}: context) => {
  let color = event.abilityId == "82F1" ? "light" : "dark"
  switch (firstTowerTarget(state), Compass.measured(event.x)) {
  | (Some(tower), Some(x)) if tower.color == color => {
      ...state,
      engrave: {...state.engrave, tetherSide: Null.make(x > 100.0 ? "W" : "E")},
    }
  | _ => state
  }
}

let warnDropSide = ({state, event, world}: context): decision<state> =>
  switch ownTower(state, world.player.id) {
  | None => {}
  | Some(tower) =>
    let durationMs = 6000.0
    let alert = switch (
      Compass.measured(event.targetSnapshot.x),
      state.engrave.tetherSide->Null.toOption,
    ) {
    | (Some(x), Some(tetherSide)) =>
      let side = x > 100.0 ? "E" : "W"
      let spot = side == tetherSide ? "corner" : "platform"
      authoredAlert(
        "engravementDropSide",
        ~options={durationMs, values: dict{"color": tower.color, "spot": spot}},
      )
    | _ =>
      authoredAlert("dropTowerColor", ~options={durationMs, values: dict{"color": tower.color}})
    }
    {alerts: [alert]}
  }

let warnSoakOrBait = ({state, event, world}: context): decision<state> =>
  switch (world.player.id, ownTower(state, world.player.id), firstTowerTarget(state)) {
  | (Some(_), None, Some(tower)) =>
    let tilt = event.effectId == "DF8" ? "light" : "dark"
    let key = tilt == tower.color ? "baitLineCleaves" : "engravementSoakTower"
    {alerts: [authoredAlert(key, ~options={values: dict{"color": tower.color}})]}
  | _ => {}
  }

let secondSpread: effectMatch = {effectId: One("DFA")}

let rules = [
  bindExecution({
    id: "engrave-round",
    eventKind: ActionExecution,
    match: {abilityId: One("8305"), source: athena},
    updateState: advanceRound,
  }),
  bindTether({
    id: "engrave-tether-source",
    eventKind: Tether,
    match: {id: Many(tetherIds), source: anthropos},
    condition: collectingCrystals,
    updateState: rememberCrystal,
  }),
  bindEffect({
    id: "engrave-tower-target",
    eventKind: GainsEffect,
    match: {effectId: Many(towerEffects)},
    condition: collectingTowers,
    updateState: rememberTower,
  }),
  bindAbility({
    id: "engrave-beam",
    eventKind: StartsUsing,
    match: {abilityId: Many(["82F1", "82F2"]), source: anthropos},
    condition: personalRound(1),
    postRun: warnBeam,
  }),
  bindEffect({
    id: "engrave-tower-soak",
    eventKind: GainsEffect,
    match: {effectId: Many(tiltEffects)},
    condition: shouldSoak,
    suppressMs: Fixed(5000.0),
    postRun: warnSoak,
  }),
  bindEffect({
    id: "engrave-two-assignment",
    eventKind: GainsEffect,
    match: {effectId: Many(tiltEffects->Array.concat(towerEffects)->Array.concat(beamEffects))},
    condition: personalRound(2),
    suppressMs: Fixed(30000.0),
    updateState: rememberAssignment,
  }),
  bindEffect({
    id: "engrave-two-spread-reminder",
    eventKind: GainsEffect,
    match: secondSpread,
    condition: personalReminder(2, _),
    task: currentMark,
    guard: EffectReminder.isActive,
    delayMs: Fixed(6500.0),
    alert: authoredAlert("spreadLater", ~options=info),
  }),
  bindEffect({
    id: "engrave-two-spread",
    eventKind: GainsEffect,
    match: secondSpread,
    condition: personalReminder(2, _),
    task: currentMark,
    guard: EffectReminder.isActive,
    delayMs: EffectReminder.beforeExpiry(4000.0),
    response: spread(~options={severity: Alert}, ()),
  }),
  bindEffect({
    id: "engrave-two-tower-reminder",
    eventKind: GainsEffect,
    match: {effectId: Many(towerEffects->Array.concat(beamEffects))},
    condition: personalRound(2),
    delayMs: Fixed(16000.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("engrave-round")}},
    postRun: remindTower,
  }),
  bindEffect({
    id: "engrave-three-mark",
    eventKind: GainsEffect,
    match: {effectId: Many(theosEffects)},
    condition: personalRound(3),
    postRun: warnMark,
  }),
  bindEffect({
    id: "engrave-three-drop-mark",
    eventKind: GainsEffect,
    match: {effectId: Many(theosEffects)},
    condition: personalReminder(3, _),
    task: currentMark,
    guard: EffectReminder.isActive,
    delayMs: EffectReminder.beforeExpiry(4000.0),
    postRun: warnDrop,
  }),
  // The bait follows the mark expiring, so it must survive status loss.
  bindEffect({
    id: "engrave-three-mark-bait",
    eventKind: GainsEffect,
    match: {effectId: Many(theosEffects)},
    condition: personalReminder(3, _),
    delayMs: Computed(({event}: reminder) => event.durationMs),
    task: currentMark,
    alert: authoredAlert("baitLineCleaves"),
  }),
  bindEffect({
    id: "engrave-three-tower",
    eventKind: GainsEffect,
    match: {effectId: Many(towerEffects)},
    condition: personalRound(3),
    delayMs: Fixed(300.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("engrave-round")}},
    postRun: warnTowerOnYou,
  }),
  bindTether({
    id: "engrave-three-tower-tether",
    eventKind: Tether,
    match: {id: Many(tetherIds), source: anthropos},
    condition: personalRound(3),
    suppressMs: Fixed(10000.0),
    postRun: warnTowersLater,
  }),
  bindAbility({
    id: "engrave-three-tether-side",
    eventKind: StartsUsing,
    match: {abilityId: Many(["82F1", "82F2"]), source: anthropos},
    condition: thirdRound,
    updateState: rememberTetherSide,
  }),
  bindAbility({
    id: "engrave-three-drop-side",
    eventKind: ActionEffect,
    match: {abilityId: One("8312"), source: athena},
    condition: personalRound(3),
    postRun: warnDropSide,
  }),
  bindEffect({
    id: "engrave-three-soak-or-bait",
    eventKind: GainsEffect,
    match: {effectId: Many(tiltEffects)},
    condition: personalRound(3),
    suppressMs: Fixed(15000.0),
    postRun: warnSoakOrBait,
  }),
]->Array.concat([firstTower])
