open EncounterDefinition
open! FruState
module Rules = FruRules

let endOracleMechanic = FruOraclePhase.endOracleMechanic
let crystallizeActive = ({state}: context) => FruOraclePhase.current(state) == Some(Crystallize)
let effects: matchTable<crystallizeEffect> = matchEffects([
  ("CBF", Red),
  ("CC0", Blue),
  ("99E", Ice),
  ("99F", Wind),
  ("99D", Water),
  ("996", Unholy),
  ("99C", Eruption),
])
type role = RedIce | RedWind | BlueIce | BlueWater | BlueUnholy | BlueEruption
let roleName = role =>
  switch role {
  | RedIce => "redIce"
  | RedWind => "redWind"
  | BlueIce => "blueIce"
  | BlueWater => "blueWater"
  | BlueUnholy => "blueUnholy"
  | BlueEruption => "blueEruption"
  }
let namedEffects: array<(crystallizeEffect, role)> = [
  (Wind, RedWind),
  (Water, BlueWater),
  (Unholy, BlueUnholy),
  (Eruption, BlueEruption),
]
let ctRole = (observed: array<crystallizeEffect>) =>
  switch namedEffects->Array.filter(((effect, _)) => observed->Array.includes(effect)) {
  | [(_, assignment)] => Some(assignment)
  | [] if observed->Array.includes(Ice) =>
    let blue = observed->Array.includes(Blue)
    blue == observed->Array.includes(Red) ? None : Some(blue ? BlueIce : RedIce)
  | _ => None
  }
let localRole = (world: world, state: crystallize) =>
  world.player.id
  ->Option.flatMap(id => state.effects->Dict.get(id))
  ->Option.flatMap(record => ctRole(record.effects))
let redPartner = (world: world, state: crystallize, role) =>
  switch state.effects
  ->Dict.toArray
  ->Array.filter(((id, record)) =>
    !world.player.matches(id) && ctRole(record.effects) == Some(role)
  ) {
  | [partner] => Some(partner)
  | _ => None
  }

let positionDir = (x, y) =>
  switch Input.point(x, y) {
  | Some({x: 0.0, y: 0.0}) | None => None
  | Some(point) => octant(point)
  }
let eastOnRed = (world: world, partnerId) =>
  switch (world.player.role(), world.actor(partnerId).role()) {
  | (Some(role), Some(other)) if role != other =>
    Some(role == "dps" || (role == "tank" && other == "healer"))
  | _ => None
  }
let redStart = (world, state, role, spread, durationMs) => {
  let east = eastOnRed(world, redPartner(world, state, role)->Option.map(((id, _)) => id))
  switch (role, east) {
  | (RedWind, None) => authoredAlert("ctRedWindBoth", ~options={durationMs: durationMs})
  | (RedWind, Some(east)) =>
    authoredAlert(
      "ctDirection",
      ~options={durationMs, values: dict{"direction": east ? "SE" : "SW"}},
    )
  | (_, None) =>
    authoredAlert(
      "ctRedIceBoth",
      ~options={durationMs, values: dict{"stack": rotate8(spread, 4.0)}},
    )
  | (_, Some(east)) =>
    let sameSide = east == (spread == "NE")
    let values = dict{"direction": east ? "E" : "W", "followup": sameSide ? "north" : "south"}
    authoredAlert("ctRedIceStart", ~options={durationMs, values})
  }
}

let startAdvice = (world, state: crystallize, strategy) => {
  if state.startShown || strategy != "earlyPopSouth" {
    None
  } else {
    let directions =
      state.purple->Array.filterMap(id => state.hourglasses->Dict.get(id))->Set.fromArray
    let east = directions->Set.has("NE")
    let west = directions->Set.has("NW")
    let durationMs = 9000.0
    let spread = east ? "NE" : "NW"
    switch localRole(world, state) {
    | None => None
    | Some(_) if east == west => None
    | Some((RedIce | RedWind) as role) => Some(redStart(world, state, role, spread, durationMs))
    | Some(role) =>
      let eruption = role == BlueEruption
      let values = dict{
        "movement": eruption ? "spread" : "stack",
        "direction": eruption ? spread : rotate8(spread, 4.0),
      }
      Some(authoredAlert("ctBlueStart", ~options={durationMs, values}))
    }
  }
}
let observeStart = (world, state: state, next: crystallize, strategy): Rules.decision =>
  switch startAdvice(world, next, strategy) {
  | None => {state: {...state, crystallize: next}}
  | Some(alert) => {state: {...state, crystallize: {...next, startShown: true}}, alerts: [alert]}
  }
let tidalIntersection = directions =>
  switch (directions->Array.get(0), directions->Array.get(1)) {
  | (Some(first), Some(second)) =>
    [-1.0, 1.0]
    ->Array.filterMap(offset => {
      let middle = rotate8(first, offset)
      rotate8(middle, offset) == second && !isCardinal(middle) ? Some(middle) : None
    })
    ->Array.get(0)
  | _ => None
  }

let crystallizeCollectEffects_postRun = ({event, state, world, context}: context): option<
  Rules.decision,
> => {
  let observed =
    state.crystallize.effects->Dict.get(event.targetId)->Option.mapOr([], record => record.effects)
  switch effects.get(event.effectId) {
  | Some(effect) if !(observed->Array.includes(effect)) =>
    let entries = Input.collect(
      state.crystallize.effects,
      event.targetId,
      {name: event.target, effects: observed->Array.concat([effect])},
    )
    Some(observeStart(world, state, {...state.crystallize, effects: entries}, context.options.ct))
  | _ => None
  }
}
let crystallizeInitialDebuff_postRun = ({state, world}: context) => {
  let local = localRole(world, state.crystallize)
  let role = local->Option.mapOr("unknown", roleName)
  let partner = switch local {
  | Some((RedIce | RedWind) as local) =>
    redPartner(world, state.crystallize, local)->Option.map(((_, partner)) => partner.name)
  | _ => None
  }
  let (key, values) = switch partner {
  | None => ("ctDebuff", dict{"role": role})
  | Some(partner) => ("ctDebuffPartner", dict{"role": role, "partner": partner})
  }
  Rules.alerts([authoredAlert(key, ~options={...Rules.info, durationMs: 8000.0, values})])
}
let crystallizeHourglass_postRun = ({event, state, world, context}: context) =>
  positionDir(event.x, event.y)->Option.map(direction => {
    let hourglasses = Input.collect(state.crystallize.hourglasses, event.id, direction)
    observeStart(world, state, {...state.crystallize, hourglasses}, context.options.ct)
  })
let crystallizePurpleHourglass_condition = ({state, event} as context: context) =>
  crystallizeActive(context) &&
  state.crystallize.purple->Array.length < 2 &&
  !(state.crystallize.purple->Array.includes(event.sourceId))
let crystallizePurpleHourglass_postRun = ({event, state, world, context}: context) => {
  let purple = state.crystallize.purple->Array.concat([event.sourceId])
  observeStart(world, state, {...state.crystallize, purple}, context.options.ct)
}
let crystallizeCleanse_postRun = ({state, world, context}: context) => {
  let appearance = {...Rules.info, durationMs: 8000.0}
  switch localRole(world, state.crystallize) {
  | None => None
  | Some(RedIce | RedWind) =>
    Some(Rules.alerts([authoredAlert("ctAvoidCleanse", ~options=appearance)]))
  | Some(_) if context.options.ct != "earlyPopSouth" =>
    Some(Rules.alerts([authoredAlert("ctCleanse", ~options=appearance)]))
  | Some(role) =>
    let direction = switch role {
    | BlueWater => "SE"
    | BlueUnholy => "E"
    | BlueEruption => "W"
    | BlueIce => "SW"
    | RedIce | RedWind => "unknown"
    }
    Some(
      Rules.alerts([
        authoredAlert(
          "ctCleanseSpot",
          ~options={...appearance, values: dict{"direction": direction}},
        ),
      ]),
    )
  }
}
let crystallizeTidalLight_condition = ({state} as context: context) =>
  crystallizeActive(context) && state.crystallize.tidal->Array.length < 2
let crystallizeTidalLight_updateState = ({event, state}: context) =>
  switch positionDir(event.x, event.y) {
  | Some(direction) if !(state.crystallize.tidal->Array.includes(direction)) => {
      ...state,
      crystallize: {
        ...state.crystallize,
        tidal: state.crystallize.tidal->Array.concat([direction]),
      },
    }
  | _ => state
  }
let localCrystallize = context => crystallizeActive(context) && isYou(context)
let warnRewind = ({state}: EffectReminder.context<state>) => {
  let appearance = {countdownMs: 8000.0}
  let alert = switch tidalIntersection(state.crystallize.tidal) {
  | None => authoredAlert("ctRewind", ~options=appearance)
  | Some(direction) =>
    authoredAlert(
      "ctRewindDirection",
      ~options={...appearance, values: dict{"direction": direction}},
    )
  }
  Rules.alerts([alert])
}

let rules = [
  bindAbility({
    id: "crystallize-time",
    eventKind: StartsUsing,
    match: {abilityId: One("9D6A"), source: oracle},
    delayMs: Fixed(3000.0),
    task: {cancelOn: endOracleMechanic},
    response: bigAoe(~options={durationMs: 7000.0}, ()),
  }),
  bindEffectDecision({
    id: "crystallize-collect-effects",
    eventKind: GainsEffect,
    match: {effectId: Many(["CBF", "CC0", "99E", "99F", "99D", "996", "99C"])},
    condition: crystallizeActive,
    postRun: crystallizeCollectEffects_postRun,
  }),
  bindEffect({
    id: "crystallize-initial-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["CBF", "CC0", "99E", "99F", "99D", "996", "99C"])},
    condition: crystallizeActive,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(400.0),
    task: {cancelOn: endOracleMechanic},
    postRun: crystallizeInitialDebuff_postRun,
  }),
  bindCombatantDecision({
    id: "crystallize-hourglass",
    eventKind: AddedCombatant,
    match: {npcBaseId: One("17837")},
    condition: crystallizeActive,
    postRun: crystallizeHourglass_postRun,
  }),
  bindTether({
    id: "crystallize-purple-hourglass",
    eventKind: Tether,
    match: {id: One("0085")},
    condition: crystallizePurpleHourglass_condition,
    postRun: crystallizePurpleHourglass_postRun,
  }),
  bindAbilityDecision({
    id: "crystallize-cleanse",
    eventKind: ActionEffect,
    match: {abilityId: One("9D55")},
    condition: crystallizeActive,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(2000.0),
    task: {cancelOn: endOracleMechanic},
    postRun: crystallizeCleanse_postRun,
  }),
  bindAbility({
    id: "crystallize-tidal-light",
    eventKind: StartsUsing,
    match: {abilityId: One("9D3B")},
    condition: crystallizeTidalLight_condition,
    updateState: crystallizeTidalLight_updateState,
  }),
  bindEffect({
    id: "crystallize-drop-rewind",
    eventKind: GainsEffect,
    match: {effectId: One("1070")},
    condition: FruOraclePhase.personalReminder(Crystallize, _),
    delayMs: EffectReminder.beforeExpiry(8000.0),
    task: EffectReminder.replaceOnRefresh(~cancelOn=endOracleMechanic, ()),
    guard: EffectReminder.isActive,
    postRun: warnRewind,
  }),
  onGainsEffect(
    "crystallize-spirit-taker",
    {effectId: One("994")},
    callout("ctSpreadAvoidCrystal"),
    ~condition=localCrystallize,
  ),
]
