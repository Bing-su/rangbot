open EncounterDefinition
open! FruState
module Rules = FruRules
let endOracleMechanic = FruOraclePhase.endOracleMechanic
let isApocalypse = ({state}: context) => FruOraclePhase.current(state) == Some(Apocalypse)
let positionAgeMs = 750.0

let side = x =>
  switch x {
  | Some(x) if x > center.x => Null.make(East)
  | Some(x) if x < center.x => Null.make(West)
  | _ => Null.null
  }
let observedX = (world: world, id) =>
  ActorPositionEvidence.available(world.actorPosition, id, positionAgeMs)->Option.map(sample =>
    sample.x
  )
let waterDuration = durationMs =>
  if durationMs < 11000.0 {
    Short
  } else if durationMs < 30000.0 {
    Medium
  } else {
    Long
  }

let isSwapped = (state: apocalypse) =>
  switch (state.originalSide->Null.toOption, state.firstStackSide->Null.toOption) {
  | (Some(original), Some(first)) => original != first
  | _ => false
  }
let waterAssignment = (state: apocalypse, world) =>
  switch world.player.id {
  | None => None
  | Some(id) =>
    switch state.debuffs->Dict.get(id) {
    | Some(me) =>
      let partners =
        state.debuffs
        ->Dict.toArray
        ->Array.filter(((actorId, record)) =>
          !world.player.matches(actorId) && record.duration == me.duration
        )
      let partner = switch partners {
      | [(_, partner)] => Some(partner.name)
      | _ => None
      }
      Some((waterKey(me.duration), partner))
    | None =>
      let unmarked =
        futuresParty(world)->Option.mapOr([], party =>
          party->Array.filter(member => !(state.debuffs->Dict.has(member.id)))
        )
      if unmarked->Array.length != 2 {
        None
      } else {
        let partner =
          unmarked
          ->Array.find(member => !world.player.matches(member.id))
          ->Option.flatMap(member => member.name->Null.toOption)
        Some(("none", partner))
      }
    }
  }

let oppositePair = start => {
  let opposing = rotate8(start, 4.0)
  directions8->Array.indexOf(start) < directions8->Array.indexOf(opposing)
    ? (start, opposing)
    : (opposing, start)
}
let safePair = (state: apocalypse, steps) =>
  switch (state.start->Null.toOption, state.rotation->Null.toOption) {
  | (Some(start), Some(rotation)) =>
    Some(oppositePair(rotate8(start, -.steps *. Int.toFloat(rotation))))
  | _ => None
  }

let apocalypseGeometry = (state: apocalypse, point: Compass.point, heading) => {
  let facing = Input.direction8(Compass.headingBearingRadians(heading))
  if Compass.round(point.x) == center.x && Compass.round(point.y) == center.y {
    state.start->Null.toOption->Option.isNone ? {...state, start: Null.make(facing)} : state
  } else if state.rotation->Null.toOption->Option.isSome {
    state
  } else {
    switch octant(point) {
    | None => state
    | Some(placement) =>
      let delta = mod(
        directions8->Array.indexOf(facing) - directions8->Array.indexOf(placement) + 8,
        8,
      )
      switch delta {
      | 0 | 4 => state
      | _ => {...state, rotation: Null.make(delta < 4 ? 1 : -1)}
      }
    }
  }
}

type playerTracking = {
  reference: Null.t<PositionEvidence.reference>,
  matchesReference: Null.t<PositionEvidence.reference> => bool,
}
external tracking: Input.player => playerTracking = "%identity"
type sideCapture = {player: Null.t<PositionEvidence.reference>}
external sideRule: positionRule<
  effectEvent,
  effectMatch,
  captured<sideCapture>,
  state,
  option<Rules.decision>,
  sideCapture,
> => trigger = "%identity"
let apocalypseOriginalSide_condition = ({state}: captured<sideCapture>) =>
  FruOraclePhase.current(state) == Some(Apocalypse)
let apocalypseOriginalSide_capture = ({world}: captured<sideCapture>): sideCapture => {
  player: tracking(world.player).reference,
}
let apocalypseOriginalSide_guard = ({capture, world}: captured<sideCapture>) =>
  tracking(world.player).matchesReference(capture.player)
let apocalypseOriginalSide_request = ({capture, world}: captured<sideCapture>) =>
  switch capture.player->Null.toOption {
  | Some(player) if observedX(world, player.id)->Option.isNone =>
    Some(
      PositionQueryFields.actors({
        actorIds: [player.id],
        maxAgeMs: positionAgeMs,
        timeoutMs: positionAgeMs,
      }),
    )
  | _ => None
  }
let apocalypseOriginalSide_postRun = (
  {capture, world, query, state}: captured<sideCapture>,
): option<Rules.decision> =>
  switch (capture.player->Null.toOption, state.apocalypse.originalSide->Null.toOption) {
  | (Some(player), None) =>
    let x = switch PositionQueryFields.positions(query) {
    | Some(positions) =>
      positions
      ->Array.find(position => world.player.matches(position.actorId))
      ->Option.map(position => position.x)
    | None => observedX(world, player.id)
    }
    Some({state: {...state, apocalypse: {...state.apocalypse, originalSide: side(x)}}})
  | _ => None
  }

external memory: Input.event => MemoryFields.event = "%identity"
let isApocalypseActor = ({event} as context: context) =>
  isApocalypse(context) && MemoryFields.memoryNpcId(memory(event)) == Some("1EB0FF")
let apocalypseDarkWater_postRun = ({event, state, world, nowMs}: context): option<
  Rules.decision,
> => {
  let apocalypse = state.apocalypse
  if (
    apocalypse.debuffs->Dict.has(event.targetId) ||
      apocalypse.debuffs->Dict.keysToArray->Array.length >= 6
  ) {
    None
  } else {
    let duration = waterDuration(event.durationMs)
    let debuffs = Input.collect(apocalypse.debuffs, event.targetId, {name: event.target, duration})
    let firstStackMs = switch (apocalypse.firstStackMs->Null.toOption, duration) {
    | (None, Short) => Null.make(nowMs +. event.durationMs)
    | _ => apocalypse.firstStackMs
    }
    let apocalypse = {...apocalypse, firstStackMs, debuffs}
    let next = {...state, apocalypse}
    let assignment =
      debuffs->Dict.keysToArray->Array.length == 6 ? waterAssignment(apocalypse, world) : None
    switch assignment {
    | None => Some({state: next})
    | Some((duration, partner)) =>
      let (key, values) = switch partner {
      | None => ("apocWater", dict{"duration": duration})
      | Some(partner) => ("apocWaterPartner", dict{"duration": duration, "partner": partner})
      }
      Some({
        state: next,
        alerts: [authoredAlert(key, ~options={...Rules.info, durationMs: 6000.0, values})],
      })
    }
  }
}
let apocalypseFirstStackSide_condition = context => isApocalypse(context) && isYou(context)
let apocalypseFirstStackSide_updateState = ({event, state, nowMs}: context) =>
  switch (
    state.apocalypse.firstStackMs->Null.toOption,
    state.apocalypse.firstStackSide->Null.toOption,
    event.targetSnapshot.x,
  ) {
  // Later stacks cannot stand in for a missed first stack.
  | (Some(first), None, Compass.Measured(x)) if Compass.absolute(nowMs -. first) <= 2500.0 => {
      ...state,
      apocalypse: {...state.apocalypse, firstStackSide: side(Some(x))},
    }
  | _ => state
  }
let apocalypseCollectSpawns_updateState = ({event, state}: context) => {
  let event = memory(event)
  switch (MemoryFields.memoryPosition(event), MemoryFields.memoryNumber(event, "Heading")) {
  | (Some({x, y}), Some(heading)) => {
      ...state,
      apocalypse: apocalypseGeometry(state.apocalypse, {x, y}, heading),
    }
  | _ => state
  }
}
let pairValues = ((first, second)) => dict{"first": first, "second": second}
let apocalypseSafePreview_postRun = ({state}: context) =>
  safePair(state.apocalypse, 1.0)->Option.map(pair =>
    Rules.alerts([
      silentAlert("apocPreview", {...Rules.info, durationMs: 8200.0, values: pairValues(pair)}),
    ])
  )
let apocalypseSafe_postRun = ({state, world, context}: context) =>
  switch (safePair(state.apocalypse, 1.0), state.apocalypse.rotation->Null.toOption) {
  | (Some((first, second)), Some(rotation)) =>
    let towardFirst = rotate8(first, -.Int.toFloat(rotation))
    let towardSecond = rotate8(second, -.Int.toFloat(rotation))
    let appearance = {...Rules.info, durationMs: 11000.0}
    let alert = switch world.player.role() {
    | Some(role) if context.options.apoc == "dpsNE-CW" =>
      let firstIsDps = ["NE", "E", "SE", "S"]->Array.includes(first)
      let useFirst = firstIsDps == (role == "dps")
      let values = dict{
        "safe": useFirst ? first : second,
        "toward": useFirst ? towardFirst : towardSecond,
      }
      authoredAlert("apocSafeSide", ~options={...appearance, values})
    | _ =>
      let values = dict{
        "first": first,
        "second": second,
        "towardFirst": towardFirst,
        "towardSecond": towardSecond,
      }
      authoredAlert("apocSafeBoth", ~options={...appearance, values})
    }
    Some(Rules.alerts([alert]))
  | _ => None
  }
let apocalypseSecondStacks_postRun = ({state}: context) =>
  isSwapped(state.apocalypse) ? Rules.alert("apocStacksSwapped") : Rules.infoAlert("global.stacks")
let apocalypseTankJumpBait_condition = ({world} as context: context) =>
  isApocalypse(context) && world.player.isRole("tank")
let apocalypseTankJumpBait_postRun = ({state}: context) =>
  safePair(state.apocalypse, 2.0)->Option.map(pair =>
    Rules.alerts([
      authoredAlert(
        "apocBait",
        ~options={...Rules.info, durationMs: 2000.0, values: pairValues(pair)},
      ),
    ])
  )
let darkestDance_postRun = ({state}: context) => {
  let key = isSwapped(state.apocalypse) ? "apocKnockbackSwapped" : "apocKnockback"
  Rules.alerts([authoredAlert(key, ~options={durationMs: 7000.0})])
}

let rules = [
  sideRule({
    id: "apocalypse-original-side",
    eventKind: GainsEffect,
    match: {effectId: One("99D")},
    condition: apocalypseOriginalSide_condition,
    suppressMs: Fixed(1000.0),
    task: {cancelOn: endOracleMechanic},
    capture: apocalypseOriginalSide_capture,
    guard: apocalypseOriginalSide_guard,
    request: apocalypseOriginalSide_request,
    postRun: apocalypseOriginalSide_postRun,
  }),
  Rules.effectDecision({
    id: "apocalypse-dark-water",
    eventKind: GainsEffect,
    match: {effectId: One("99D")},
    condition: isApocalypse,
    postRun: apocalypseDarkWater_postRun,
  }),
  bindAbility({
    id: "apocalypse-first-stack-side",
    eventKind: ActionEffect,
    match: {abilityId: One("9D4F")},
    condition: apocalypseFirstStackSide_condition,
    updateState: apocalypseFirstStackSide_updateState,
  }),
  bindMemory({
    id: "apocalypse-collect-spawns",
    eventKind: CombatantMemory,
    match: {change: One("Add")},
    condition: isApocalypseActor,
    updateState: apocalypseCollectSpawns_updateState,
  }),
  bindMemory({
    id: "apocalypse-safe-preview",
    eventKind: CombatantMemory,
    match: {change: One("Add")},
    condition: isApocalypseActor,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(900.0),
    task: {cancelOn: endOracleMechanic},
    postRun: apocalypseSafePreview_postRun,
  }),
  bindMemory({
    id: "apocalypse-safe",
    eventKind: CombatantMemory,
    match: {change: One("Add")},
    condition: isApocalypseActor,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(9200.0),
    task: {cancelOn: endOracleMechanic},
    postRun: apocalypseSafe_postRun,
  }),
  bindEffect({
    id: "apocalypse-first-stacks",
    eventKind: GainsEffect,
    match: {effectId: One("99D")},
    condition: isApocalypse,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(6000.0),
    task: {cancelOn: endOracleMechanic},
    alert: authoredAlert("apocStackThenSpread", ~options={durationMs: 3500.0}),
  }),
  bindEffect({
    id: "apocalypse-spirit-taker",
    eventKind: GainsEffect,
    match: {effectId: One("99D")},
    condition: isApocalypse,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(9800.0),
    task: {cancelOn: endOracleMechanic},
    response: spread(~options={durationMs: 2000.0}, ()),
  }),
  bindAbility({
    id: "apocalypse-second-stacks",
    eventKind: ActionEffect,
    match: {abilityId: One("9D52"), source: oracle},
    condition: isApocalypse,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(1000.0),
    task: {cancelOn: endOracleMechanic},
    postRun: apocalypseSecondStacks_postRun,
  }),
  bindAbilityDecision({
    id: "apocalypse-tank-jump-bait",
    eventKind: StartsUsing,
    match: {abilityId: One("9CF5"), source: oracle},
    condition: apocalypseTankJumpBait_condition,
    delayMs: Fixed(3000.0),
    task: {cancelOn: endOracleMechanic},
    postRun: apocalypseTankJumpBait_postRun,
  }),
  bindAbility({
    id: "darkest-dance",
    eventKind: ActionEffect,
    match: {abilityId: One("9CF5"), source: oracle},
    suppressMs: Fixed(1000.0),
    postRun: darkestDance_postRun,
  }),
]
