open EncounterDefinition
open! FruState
module Rules = FruRules

let knockbackOrder = ["N", "NW", "W", "SW", "S", "SE", "E", "NE"]
let update = (state: state, frost: frostState) => {...state, frost}
let directionFromCenter = (x, y) =>
  switch Input.point(x, y) {
  | Some({x: 0.0, y: 0.0}) | None => None
  | Some(point) => octant(point)
  }

let rotation = (player, add, strategy) => {
  let delta = mod(directions8->Array.indexOf(add) - directions8->Array.indexOf(player) + 8, 8)
  if strategy == "aacc" {
    if delta == 0 || delta == 4 {
      "sinboundFastClockwise"
    } else if delta < 4 {
      "global.counterclockwise"
    } else {
      "global.clockwise"
    }
  } else {
    switch delta {
    | 0 => "sinboundAddHere"
    | 4 => "sinboundAddOpposite"
    | _ => delta < 4 ? "sinboundAddClockwise" : "sinboundAddCounterclockwise"
    }
  }
}

let lightsteeped = (world: world) =>
  world.player.id
  ->Option.flatMap(id => world.latestStatusApplication(id, ["8D1"]))
  ->Option.flatMap(status => {
    let current = world.statusEffect(keyOfStatus(status.event))
    if current.kind == "active" {
      current.observation->Option.map(status => Float.parseInt(status.event.count, ~radix=16))
    } else {
      None
    }
  })

let routineStarts = [
  ("9CFF", Diamond),
  ("9CF3", Mirror),
  ("9D14", Rampant),
  ("9D49", Finished),
  ("9D36", Finished),
]
let casts = matchAbility(routineStarts)
let impacts = matchAbility(routineStarts->Array.concat([("9D21", Finished), ("9D22", Finished)]))

let frostOrder = [Diamond, Mirror, Rampant, Finished]
let enterRoutine = (state: state, mechanic) => {
  // The impact can recover a missed cast or confirm a routine already collecting targets.
  if (
    state.frost.mechanic
    ->Null.toOption
    ->Option.mapOr(false, current =>
      frostOrder->Array.indexOf(current) >= frostOrder->Array.indexOf(mechanic)
    )
  ) {
    state
  } else {
    update(state, {...initialFrost(), mechanic: Null.make(mechanic)})
  }
}

let observeRoutine = (table: matchTable<frostMechanic>) =>
  ({event, state}: context) =>
    switch table.get(event.abilityId) {
    | Some(mechanic) => enterRoutine(state, mechanic)
    | None => state
    }

let enterDiamond = ({state}: context) => enterRoutine(state, Diamond)
let diamondDust: executionMatch = {source: frost, abilityId: One("9D05")}

let inMechanic = mechanic =>
  ({state}: context) => state.frost.mechanic->Null.toOption == Some(mechanic)

let frostRoutines = [
  bindAbility({
    id: "frost-routine-cast",
    eventKind: StartsUsing,
    match: {abilityId: Many(casts.keys)},
    updateState: observeRoutine(casts),
  }),
  bindExecution({
    id: "frost-routine-impact",
    eventKind: ActionExecution,
    match: {abilityId: Many(impacts.keys)},
    updateState: observeRoutine(impacts),
  }),
]

let rememberFirstSlap = ({event, state}: context) =>
  update(state, {...state.frost, firstSlap: Null.make(event.targetId)})
let warnSecondSlap = ({event, state, world} as context: context) => {
  let local = isYou(context)
  let severity = local || world.player.isRole("healer") ? Alert : Info
  if local {
    Rules.alerts([authoredAlert("global.tankBusterOnYou", ~options={severity: severity})])
  } else {
    let status = world.statusEffect({
      effectId: "1042",
      sourceId: event.sourceId,
      targetId: event.targetId,
    })
    let cleanse =
      state.frost.firstSlap->Null.toOption == Some(event.targetId) &&
      status.kind == "active" &&
      world.player.hasCapability("cleanse")
    let key = cleanse ? "slapCleanse" : "global.tankBusterOnPlayer"
    Rules.alerts([authoredAlert(key, ~options={severity, values: dict{"player": event.target}})])
  }
}
let rememberKick = ({event, state}: context) =>
  update(state, {...state.frost, kick: Null.make(event.abilityId == "9D0A" ? GetOut : GetIn)})
let needsIcicle = ({state}: context) => state.frost.icicles->Array.length < 2
let collectIcicle = ({event, state}: context) => {
  let first = state.frost.icicles->Array.get(0)
  switch directionFromCenter(event.x, event.y) {
  | Some(dir) if first->Option.mapOr(true, first => rotate8(first, 4.0) == dir) =>
    let icicles =
      state.frost.icicles
      ->Array.concat([dir])
      ->Array.toSorted((a, b) =>
        Int.compare(knockbackOrder->Array.indexOf(a), knockbackOrder->Array.indexOf(b))
      )
    update(state, {...state.frost, icicles})
  | _ => state
  }
}
let assignFrigidStone = ({event, state, world}: context): option<Rules.decision> => {
  let {frigidTargets, icicles, kick} = state.frost
  if frigidTargets->Array.length >= 4 || frigidTargets->Array.includes(event.targetId) {
    None
  } else {
    let targets = frigidTargets->Array.concat([event.targetId])
    let next = update(state, {...state.frost, frigidTargets: targets})
    if targets->Array.length != 4 {
      Some({state: next})
    } else {
      let puddle = targets->Array.some(world.player.matches)
      let side = switch (icicles->Array.get(0), icicles->Array.get(1)) {
      | (Some(first), Some(_)) => isCardinal(first) == puddle ? "intercards" : "cardinals"
      | _ => "unknown"
      }
      let values = dict{
        "kick": kick->Null.toOption->Option.mapOr("unknown", kickKey),
        "side": side,
        "assignment": puddle ? "dropPuddle" : "bait",
      }
      Some({state: next, alerts: [authoredAlert("frigidStone", ~options={values: values})]})
    }
  }
}

let warnHeavenlyStrike = ({state}: context) => {
  let options: calloutOptions = {durationMs: 3500.0}
  let alert = switch (state.frost.icicles->Array.get(0), state.frost.icicles->Array.get(1)) {
  | (Some(first), Some(second)) =>
    authoredAlert(
      "heavenlyStrike",
      ~options={...options, values: dict{"first": first, "second": second}},
    )
  | _ => authoredAlert("global.knockback", ~options)
  }
  Rules.alerts([alert])
}
let rememberHolyClone = ({event, state}: context) =>
  update(
    state,
    {...state.frost, holyDirection: directionFromCenter(event.x, event.y)->Null.fromOption},
  )
let warnHolyRotation = ({event, state, context}: context): option<Rules.decision> =>
  switch (
    directionFromCenter(event.targetSnapshot.x, event.targetSnapshot.y),
    state.frost.holyDirection->Null.toOption,
  ) {
  | (Some(player), Some(add)) =>
    let key = rotation(player, add, context.options.sinboundRotate)
    Some(Rules.alerts([authoredAlert(key, ~options={...info, durationMs: 5000.0})]))
  | _ => None
  }
let warnFirstSilence = ({context, event}: context) => {
  let stillness = event.abilityId == "9D01"
  if !stillness && context.options.sinboundRotate == "aacc" {
    Rules.alerts([authoredAlert("stayFront", ~options={...info, durationMs: 2800.0})])
  } else {
    Rules.alerts([
      authoredAlert(
        stillness ? "global.getBehind" : "global.goFront",
        ~options={durationMs: 2800.0},
      ),
    ])
  }
}
let warnSecondSilence = ({event}: context) =>
  Rules.alert(event.abilityId == "9D01" ? "global.goFront" : "global.getBehind")
let warnMirrorBanish = ({event}: context) =>
  Rules.infoAlert(event.abilityId == "9D1C" ? "global.stackWithPartner" : "global.spread")

let assignRampantPuddles = ({event, state, world}: context): option<Rules.decision> => {
  let puddles = state.frost.puddles
  if puddles->Array.length >= 2 || puddles->Array.some(target => target.id == event.targetId) {
    None
  } else {
    let target = target(event)
    let next = update(state, {...state.frost, puddles: puddles->Array.concat([target])})
    switch puddles->Array.get(0) {
    | None => Some({state: next})
    | Some(first) =>
      let alert = if world.player.matches(first.id) || world.player.matches(target.id) {
        let other = world.player.matches(first.id) ? target.name : first.name
        authoredAlert("rampantPuddle", ~options={values: dict{"other": other}})
      } else {
        authoredAlert(
          "rampantTether",
          ~options={values: dict{"first": first.name, "second": target.name}},
        )
      }
      Some({state: next, alerts: [alert]})
    }
  }
}
// Holy Light can be the first observation when joining mid-mechanic.
let firstMiddleTower = ({state}: context) =>
  switch state.frost.mechanic->Null.toOption {
  | None | Some(Rampant) => !state.frost.firstHolyLight
  | Some(Diamond | Mirror | Finished) => false
  }
let warnMiddleTower = ({state, world}: context): Rules.decision => {
  let next = update(state, {...state.frost, firstHolyLight: true})
  let alert = switch lightsteeped(world) {
  | None => authoredAlert("middleTowerCheck")
  | Some(2.0) => authoredAlert("middleTowerSoak")
  | Some(_) => authoredAlert("middleTowerAvoid", ~options=info)
  }
  {state: next, alerts: [alert]}
}
let warnRampantBanish = ({event, world}: context) => {
  let movement = event.abilityId == "9D1C" ? "stackWithPartner" : "spread"
  let alert =
    lightsteeped(world) == Some(2.0)
      ? authoredAlert("afterMiddleTower", ~options={values: dict{"movement": movement}})
      : authoredAlert("global." ++ movement)
  Rules.alerts([alert])
}
let junctionRaidwide = Rules.bindDefeat({
  id: "junction-raidwide",
  eventKind: WasDefeated,
  match: {target: "Ice Veil"},
  delayMs: Fixed(5000.0),
  response: bigAoe(),
})

let rules = frostRoutines->Array.concat([
  bindAbility({
    id: "quadruple-slap-first",
    eventKind: StartsUsing,
    match: {source: frost, abilityId: One("9CFF")},
    response: tankBuster(),
    updateState: rememberFirstSlap,
  }),
  bindAbility({
    id: "quadruple-slap-second",
    eventKind: StartsUsing,
    match: {source: frost, abilityId: One("9D00")},
    postRun: warnSecondSlap,
  }),
  bindAbility({
    id: "diamond-dust",
    eventKind: StartsUsing,
    match: asCastMatch(diamondDust),
    response: bigAoe(),
    updateState: enterDiamond,
  }),
  bindExecution({
    id: "diamond-dust-impact",
    eventKind: ActionExecution,
    match: diamondDust,
    updateState: enterDiamond,
  }),
  bindAbility({
    id: "diamond-dust-kick",
    eventKind: StartsUsing,
    match: {source: "Oracle's Reflection", abilityId: Many(["9D0A", "9D0B"])},
    condition: inMechanic(Diamond),
    updateState: rememberKick,
  }),
  bindCastExtra({
    id: "diamond-dust-icicles",
    eventKind: StartsUsingExtra,
    match: {id: One("9D06")},
    condition: needsIcicle,
    updateState: collectIcicle,
  }),
  bindMarkerDecision({
    id: "diamond-dust-frigid-stone",
    eventKind: HeadMarker,
    match: {markerId: One("0159")},
    condition: inMechanic(Diamond),
    postRun: assignFrigidStone,
  }),
  bindExecution({
    id: "heavenly-strike",
    eventKind: ActionExecution,
    match: {abilityId: One("9D07")},
    suppressMs: Fixed(1000.0),
    postRun: warnHeavenlyStrike,
  }),
  bindAbility({
    id: "sinbound-holy-clone",
    eventKind: StartsUsing,
    match: {abilityId: One("9D10")},
    updateState: rememberHolyClone,
  }),
  bindAbilityDecision({
    id: "sinbound-holy-rotation",
    eventKind: ActionEffect,
    match: {abilityId: One("9D0F")},
    condition: isYou,
    delayMs: Fixed(1000.0),
    postRun: warnHolyRotation,
  }),
  onGainsEffect(
    "shining-armor",
    {effectId: One("8E1")},
    callout("lookAway", ~options={severity: Alarm, countdownMs: 4900.0}),
    ~condition=inMechanic(Diamond),
    ~suppressMs=1000.0,
  ),
  bindAbility({
    id: "twin-silence-first",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9D01", "9D02"])},
    postRun: warnFirstSilence,
  }),
  bindAbility({
    id: "twin-silence-second",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9D01", "9D02"])},
    delayMs: Fixed(2900.0),
    postRun: warnSecondSilence,
  }),
  onCast(
    "mirror-mirror-bait",
    {source: frost, abilityId: One("9D0B")},
    callout("baitCleave"),
    ~condition=inMechanic(Mirror),
    ~delayMs=Fixed(1000.0),
  ),
  onCast(
    "reflected-scythe-bait",
    {abilityId: One("9D0D")},
    callout("baitCleave"),
    ~delayMs=Fixed(5000.0),
    ~suppressMs=1000.0,
  ),
  bindAbility({
    id: "mirror-mirror-banish",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9D1C", "9D1D"])},
    condition: inMechanic(Mirror),
    postRun: warnMirrorBanish,
  }),
  bindMarkerDecision({
    id: "light-rampant-puddles",
    eventKind: HeadMarker,
    match: {markerId: One("0177")},
    condition: inMechanic(Rampant),
    postRun: assignRampantPuddles,
  }),
  bindExecution({
    id: "light-rampant-middle-tower",
    eventKind: ActionExecution,
    match: {source: "Holy Light", abilityId: One("9D1B")},
    condition: firstMiddleTower,
    postRun: warnMiddleTower,
  }),
  bindAbility({
    id: "light-rampant-banish",
    eventKind: StartsUsing,
    match: {source: frost, abilityId: Many(["9D1C", "9D1D"])},
    condition: inMechanic(Rampant),
    guard: inMechanic(Rampant),
    delayMs: Fixed(500.0),
    postRun: warnRampantBanish,
  }),
  onCast("the-house-of-light", {source: frost, abilityId: One("9CFD")}, callout("global.protean")),
  onCast(
    "absolute-zero",
    {source: frost, abilityId: One("9D20")},
    bigAoe(),
    ~delayMs=Fixed(4000.0),
  ),
  onLosesEffect(
    "ice-veil-vulnerable",
    {target: "Ice Veil", effectId: One("307")},
    callout("targetVeil", ~options=info),
  ),
  junctionRaidwide,
])
