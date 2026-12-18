open EncounterDefinition
module Fight = R4sState
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
let boss = Fight.boss

// Only planned Witchgleams currently contribute to the counter.
let stackValues = (hits, long) => dict{"stacks": Numeric(Int.toFloat(hits + (long ? 1 : 0)))}

let mineDirection = (event: Fight.event) =>
  switch (Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(x), Some(y)) =>
    Compass.bearingRadians({x: 100.0, y: 100.0}, {x, y})->Option.flatMap(bearing =>
      ["NE", "SE", "SW", "NW"]->Array.get(Float.toInt(Math.floor(bearing /. (Compass.pi /. 2.0))))
    )
  | _ => None
  }

let mineSafeSpot = (mines: dict<Fight.mine>, ability) => {
  let observed = mines->Dict.valuesToArray
  let single = observed->Array.filter(mine => mine.hits == 1)
  let double = observed->Array.filter(mine => mine.hits == 2)

  // An incomplete hit set can leave an exploding mine looking safe.
  if observed->Array.length != 4 || single->Array.length != 2 || double->Array.length != 2 {
    None
  } else {
    let safeSide = ability == "95EC" ? ["NW", "SW"] : ["NE", "SE"]
    switch single->Array.filter(mine => safeSide->Array.includes(mine.direction)) {
    | [mine] => Some(mine.direction)
    | _ => None
    }
  }
}

let warnPositions = ({state, world}: context): decision<state> => {
  let playerVariant = state.electropeUses > 0 || state.mines->Dict.keysToArray->Array.length > 0
  let next = {...state, electropeUses: state.electropeUses + 1, star: Null.null}
  if !playerVariant && world.combatStart()->Option.isNone {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    {
      state: next,
      alerts: [authoredAlert(playerVariant ? "electropeProtean" : "electropeCardinals")],
    }
  }
}

let rememberMine = ({state, event, world}: context): decision<state> =>
  switch world.actor(Some(event.id)).id {
  | Some(id) =>
    let mines = Dict.copy(state.mines)
    switch mineDirection(event) {
    | Some(direction) =>
      mines->Dict.set(id, {direction, hits: 0, lastHitMs: Null.null})
      {state: {...state, mines}}
    | None =>
      mines->Dict.delete(id)
      {state: {...state, mines}, diagnostic: InsufficientEvidence}
    }
  | None => {diagnostic: InsufficientEvidence}
  }

let countMineHit = ({state, event, world, nowMs}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) =>
    switch state.mines->Dict.get(id) {
    | Some(mine)
      if !(
        mine.lastHitMs->Null.toOption->Option.mapOr(false, previous => nowMs -. previous < 1000.0)
      ) =>
      let mines = Dict.copy(state.mines)
      mines->Dict.set(id, {...mine, hits: mine.hits + 1, lastHitMs: Null.make(nowMs)})
      {...state, mines}
    | _ => state
    }
  | _ => state
  }

let rememberStar = ({state, event}: context) => {
  ...state,
  star: Null.make(event.count == "2F0" ? "partners" : "spread"),
}

let warnSpark = ({state, event}: context): decision<state> => {
  let next = {...state, star: Null.null}
  let mech = state.star->Null.toOption->Option.getOr("unknown")
  let long = state.condenser->Null.toOption == Some("long")
  if state.condenser->Null.toOption->Option.isSome || state.witchgleamHits > 0 {
    let key = long ? "electropePlayerLong" : "electropePlayer"
    let dir = event.abilityId == "95EC" ? "W" : "E"
    let values = stackValues(state.witchgleamHits, long)
    values->Dict.set("dir", Text(dir))
    values->Dict.set("mech", Text(mech))
    {state: next, alerts: [authoredAlert(key)->withValues(values)]}
  } else {
    let consumed = {
      ...next,
      mines: Dict.make(),
      electropeUses: Math.Int.max(1, state.electropeUses),
    }
    switch mineSafeSpot(state.mines, event.abilityId) {
    | Some(dir) => {
        state: consumed,
        alerts: [authoredAlert("electropeMine", ~options={values: dict{"dir": dir, "mech": mech}})],
      }
    | None => {state: consumed, diagnostic: InsufficientEvidence}
    }
  }
}

type condenserContext = EffectReminder.context<state>
type castContext = {state: state, world: targetWorld}

let isLong = durationMs => durationMs > 30000.0
let rememberCondenser = ({state, event, world}: condenserContext) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) =>
    let duration = isLong(event.durationMs) ? "long" : "short"
    let condenser = world.player.matches(Some(id)) ? Null.make(duration) : state.condenser
    let condenserPlayers = Dict.copy(state.condenserPlayers)
    condenserPlayers->Dict.set(id, EffectReminder.recipient(event))
    {...state, condenser, condenserPlayers}
  | None => state
  }

let warnInitial = ({state, event, world}: condenserContext): decision<state> => {
  let long = isLong(event.durationMs)
  let same =
    state.condenserPlayers
    ->Dict.toArray
    ->Array.filterMap(((id, member)) =>
      if (
        !world.player.matches(Some(id)) &&
        isLong(member.durationMs) == long &&
        EffectReminder.hasActiveEffect(world, member.effect)
      ) {
        Some(member.name)
      } else {
        None
      }
    )
    ->Array.join(", ")
  {
    alerts: [
      authoredAlert(
        long ? "condenserLong" : "condenserShort",
        ~options={severity: Info, values: dict{"same": same}},
      ),
    ],
  }
}

let countWitchgleam = ({state}: context) => {...state, witchgleamHits: state.witchgleamHits + 1}
let longCondenser = ({state, world}: castContext) =>
  switch world.player.id->Option.flatMap(id => state.condenserPlayers->Dict.get(id)) {
  | Some(member) =>
    isLong(member.durationMs) && EffectReminder.hasActiveEffect(world, member.effect)
  | None => false
  }
let warnCondenser = ({state}: castContext): decision<state> => {
  alerts: [
    authoredAlert("condenserReminder", ~options={severity: Info})->withValues(
      stackValues(state.witchgleamHits, true),
    ),
  ],
}
let warnExpiry = ({state, event}: condenserContext): decision<state> => {
  alerts: [
    authoredAlert("condenserSpread")->withValues(
      stackValues(state.witchgleamHits, isLong(event.durationMs)),
    ),
  ],
}

let rules = [
  bindAbility({
    id: "electrope-positions",
    eventKind: StartsUsing,
    match: {abilityId: One("95C5"), source: "Wicked Thunder"},
    postRun: warnPositions,
  }),
  bindCombatantName({
    id: "electromine-collect",
    eventKind: AddedCombatant,
    match: {name: "Electromine"},
    postRun: rememberMine,
  }),
  bindAbility({
    id: "electromine-hit",
    eventKind: ActionEffect,
    match: {abilityId: One("95C7"), source: "Wicked Thunder", target: "Electromine"},
    updateState: countMineHit,
  }),
  bindCountedEffect({
    id: "star-collect",
    eventKind: GainsEffect,
    match: {effectId: One("B9A"), count: Many(["2F0", "2F1"])},
    updateState: rememberStar,
  }),
  bindAbility({
    id: "electrope-spark",
    eventKind: StartsUsing,
    match: {abilityId: Many(["95EC", "95ED"]), source: "Wicked Thunder"},
    delayMs: Fixed(200.0),
    postRun: warnSpark,
  }),
  bindEffect({
    id: "condenser-collect",
    eventKind: GainsEffect,
    match: {effectId: One("F9F")},
    updateState: rememberCondenser,
  }),
  bindEffect({
    id: "condenser-initial",
    eventKind: GainsEffect,
    match: {effectId: One("F9F")},
    condition: EffectReminder.isTarget,
    delayMs: Fixed(500.0),
    task: EffectReminder.replaceOnRefresh(),
    guard: EffectReminder.isActive,
    postRun: warnInitial,
  }),
  bindAbility({
    id: "witchgleam-self",
    eventKind: ActionEffect,
    match: {abilityId: One("9786")},
    condition: Fight.personal,
    suppressMs: Fixed(1000.0),
    updateState: countWitchgleam,
  }),
  bindAbility({
    id: "witchgleam-reminder",
    eventKind: StartsUsing,
    match: {abilityId: One("95CE"), source: "Wicked Thunder"},
    condition: longCondenser,
    guard: longCondenser,
    delayMs: Fixed(3000.0),
    postRun: warnCondenser,
  }),
  EffectReminder.personalDecision(
    "condenser-expiry",
    {effectId: One("F9F")},
    ~leadMs=7000.0,
    warnExpiry,
  ),
]
