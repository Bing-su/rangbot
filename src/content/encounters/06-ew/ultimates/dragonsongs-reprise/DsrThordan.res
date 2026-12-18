open EncounterDefinition
open! DsrState
module Rules = DsrRules

let diveKnights = ["Ser Vellguine", "Ser Paulecrain", "Ser Ignasse"]
let rageKnights = [adelphel, janlenoux]
let knightNames = diveKnights->Array.concat(rageKnights)

type knightsCapture = {sampleFromMs: float}
let selectedKnights = ({state, world}: captured<knightsCapture>, names, allowMultiple) =>
  names->Array.filterMap(name => {
    let live =
      state.knights
      ->Dict.get(name)
      ->Option.getOr([])
      ->Array.filter((actor: PositionEvidence.reference) =>
        world.actor(Some(actor.id)).matchesReference(Null.make(actor))
      )
    if !allowMultiple && live->Array.length != 1 {
      None
    } else {
      live->Array.toSorted((left, right) => String.compare(left.id, right.id))->Array.get(0)
    }
  })

let knightRequest = (context: captured<knightsCapture>, names, allowMultiple) => {
  let actors = selectedKnights(context, names, allowMultiple)
  if actors->Array.length != names->Array.length {
    None
  } else {
    Some(
      PositionQueryFields.actors({
        actorIds: actors->Array.map(actor => actor.id),
        notBeforeMs: context.capture.sampleFromMs,
        maxAgeMs: positionWindowMs,
        timeoutMs: positionWindowMs,
      }),
    )
  }
}

let knightPositions = (context: captured<knightsCapture>, names, allowMultiple) =>
  selectedKnights(context, names, allowMultiple)->Array.filterMap(actor =>
    position(
      context.world,
      Null.make(actor),
      context.capture.sampleFromMs,
      context.query,
    )->Option.map((sample): Compass.point => {x: sample.x, y: sample.y})
  )

let orderedOctants = ["NW", "N", "NE", "E", "SE", "S", "SW", "W"]
let inThordan = ({state}: context) => state.phase == Thordan
let knightsInThordan = ({state}: captured<knightsCapture>) => state.phase == Thordan
let captureAt = offsetMs =>
  ({nowMs}: captured<knightsCapture>): knightsCapture => {sampleFromMs: nowMs +. offsetMs}
let spiralThrustSafe_capture = captureAt(5000.0)
let dragonRageLocation_capture = captureAt(0.0)
let sanctityDirection_capture = captureAt(4700.0)
let spiralThrustSafe_request = context => knightRequest(context, diveKnights, false)
let dragonRageLocation_request = context => knightRequest(context, rageKnights, false)
let sanctityDirection_request = context => knightRequest(context, [janlenoux], true)

let spiralThrustSafe_postRun = context => {
  let positions = knightPositions(context, diveKnights, false)
  if positions->Array.length != 3 {
    ({}: Rules.decision)
  } else {
    let blocked =
      positions
      ->Array.filterMap(octant)
      ->Array.flatMap(direction => [direction, rotate8(direction, 4.0)])
      ->Set.fromArray
    let safe = orderedOctants->Array.filter(direction => !(blocked->Set.has(direction)))
    switch safe {
    | [dir1, dir2] =>
      Rules.alerts([
        authoredAlert(
          "spiral.safeSpots",
          ~options={...Rules.info, values: dict{"dir1": dir1, "dir2": dir2}},
        ),
      ])
    | _ => Rules.alerts([])
    }
  }
}
let dragonRageLocation_postRun = context =>
  switch knightPositions(context, rageKnights, false)->Array.map(octant) {
  | [Some(left), Some(right)] =>
    let middle = orderedOctants->Array.find(direction => {
      let before = rotate8(direction, -1.0)
      let after = rotate8(direction, 1.0)
      (before == left && after == right) || (before == right && after == left)
    })
    let alerts = middle->Option.mapOr([], direction => [
      silentAlert(
        "rage.thordanLocation",
        {
          ...Rules.info,
          durationMs: 7000.0,
          values: dict{"dir": rotate8(direction, 4.0)},
        },
      ),
    ])
    Rules.alerts(alerts)
  | _ => {}
  }

let sanctityDirection_postRun = context => {
  let key = switch knightPositions(context, [janlenoux], true)->Array.get(0) {
  | Some(knight) if knight.x < 100.0 => "sanctity.clockwise"
  | Some(knight) if knight.x > 100.0 => "sanctity.counterclock"
  | _ => "sanctity.unknown"
  }
  Rules.alerts([authoredAlert(key, ~options={...Rules.info, durationMs: 13000.0})])
}

let collectKnight = name =>
  bindCombatantName({
    id: "knight-" ++ name->String.slice(~start=4)->String.toLowerCase,
    eventKind: AddedCombatant,
    match: {name: name},
    updateState: ({state, event, world}: context) =>
      switch world.actor(Some(event.id)).reference->Null.toOption {
      | None => state
      | Some(instance) =>
        let others =
          state.knights
          ->Dict.get(name)
          ->Option.getOr([])
          ->Array.filter((actor: PositionEvidence.reference) => actor.id != instance.id)
        let knights = Input.collect(state.knights, name, others->Array.concat([instance]))
        {...state, knights}
      },
  })

let swordOneMarker = 50.0
let swordTwoMarker = 51.0
let meteorMarker = 285.0
let swords = ({state, event, world}: context, marker): Rules.decision => {
  let target = Null.make(playerTarget(event))
  let one = marker == swordOneMarker
  let swordOne = one ? target : state.swordOne
  let swordTwo = one ? state.swordTwo : target
  let alerts = world.player.matches(event.targetId)
    ? [authoredAlert(one ? "sword.sword1" : "sword.sword2", ~options={severity: Alarm})]
    : []
  switch (swordOne->Null.toOption, swordTwo->Null.toOption) {
  | (Some(first), Some(second)) =>
    let combined = silentAlert(
      "swordNames.text",
      {...Rules.info, values: dict{"name1": first.name, "name2": second.name}},
    )
    {
      state: {...state, swordOne: Null.null, swordTwo: Null.null},
      alerts: alerts->Array.concat([combined]),
    }
  | _ => {state: {...state, swordOne, swordTwo}, alerts}
  }
}

let meteors = ({state, event, world}: context): Rules.decision => {
  let targets = state.meteors
  if targets->Array.some(({id}) => id == event.targetId) {
    {}
  } else {
    let seen = targets->Array.concat([playerTarget(event)])
    let alerts = world.player.matches(event.targetId) ? [authoredAlert("meteor.meteorOnYou")] : []
    let alerts = switch seen->Array.toSorted((left, right) =>
      String.compare(left.name, right.name)
    ) {
    | [player1, player2] =>
      let first = world.actor(Some(player1.id)).role()
      let second = world.actor(Some(player2.id)).role()
      let key = switch (first, second) {
      | (Some("dps"), Some("dps")) => "meteorRole.dpsMeteors"
      | (Some(first), Some(second))
        if first != "dps" && second != "dps" => "meteorRole.tankHealerMeteors"
      | _ => "meteorRole.unknownMeteors"
      }
      let values = dict{"player1": player1.name, "player2": player2.name}
      alerts->Array.concat([
        authoredAlert(key, ~options={...Rules.info, durationMs: 10000.0, values}),
      ])
    | _ => alerts
    }
    {state: {...state, meteors: seen}, alerts}
  }
}

let thordanMarkers_postRun = context =>
  switch markerId(context) {
  | Some(marker) if marker == tripleLeapMarker && isYou(context) => Rules.alert("leap.leapOnYou")
  | Some(marker) if marker == swordOneMarker || marker == swordTwoMarker => swords(context, marker)
  | Some(marker) if marker == meteorMarker => meteors(context)
  | _ => {}
  }

external evaluateSwap: castOutput => response<context, state> = "%identity"
type severityPatch = {severity: severity}
@val @scope("Object")
external patchSeverity: (dict<unit>, authoredAlert, severityPatch) => authoredAlert = "assign"
let heavenlyHeel_postRun = context => {
  let response = tankBusterSwap(~options={swapWithoutTarget: true}, ())->evaluateSwap
  let alerts =
    response.evaluate(context).alerts
    ->Option.flatMap(alerts => alerts->Array.get(0))
    ->Option.mapOr([], alert => [patchSeverity(Dict.make(), alert, {severity: Alert})])
  Rules.alerts(alerts)
}

let rules =
  knightNames
  ->Array.map(collectKnight)
  ->Array.concat([
    bindPositionCast({
      id: "spiral-thrust-safe",
      eventKind: ActionEffect,
      match: {abilityId: One("63D3"), source: thordan},
      condition: knightsInThordan,
      suppressMs: Fixed(1000.0),
      delayMs: Fixed(5000.0),
      capture: spiralThrustSafe_capture,
      request: spiralThrustSafe_request,
      guard: knightsInThordan,
      postRun: spiralThrustSafe_postRun,
    }),
    bindPositionCast({
      id: "dragon-rage-location",
      eventKind: ActionEffect,
      match: {abilityId: One("63D7"), source: "Ser Guerrique"},
      condition: knightsInThordan,
      suppressMs: Fixed(1000.0),
      capture: dragonRageLocation_capture,
      request: dragonRageLocation_request,
      guard: knightsInThordan,
      postRun: dragonRageLocation_postRun,
    }),
    bindPositionCast({
      id: "sanctity-direction",
      eventKind: ActionEffect,
      match: {abilityId: One("63E1"), source: thordan},
      condition: knightsInThordan,
      suppressMs: Fixed(1000.0),
      delayMs: Fixed(4700.0),
      capture: sanctityDirection_capture,
      request: sanctityDirection_request,
      guard: knightsInThordan,
      postRun: sanctityDirection_postRun,
    }),
    bindMarkerObserver({
      id: "thordan-markers",
      eventKind: HeadMarker,
      condition: inThordan,
      postRun: thordanMarkers_postRun,
    }),
    onCast("ancient-quaga", {abilityId: One("63C6"), source: thordan}, aoe()),
    bindAbility({
      id: "heavenly-heel",
      eventKind: StartsUsing,
      match: {abilityId: One("63C7"), source: thordan},
      postRun: heavenlyHeel_postRun,
    }),
    onCast(
      "dragon-gaze",
      {abilityId: One("63D0"), source: thordan},
      callout("global.lookAway", ~options={durationMs: 5000.0}),
    ),
    onCast(
      "swing-right",
      {abilityId: One("63C0"), source: thordan},
      castAlert(authoredAlert("swingRight.text")),
    ),
    onCast(
      "swing-left",
      {abilityId: One("63C1"), source: thordan},
      castAlert(authoredAlert("swingLeft.text")),
    ),
  ])
