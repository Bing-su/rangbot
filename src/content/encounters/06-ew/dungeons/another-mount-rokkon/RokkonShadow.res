open EncounterDefinition
module Fight = RokkonState
module Input = CombatContext
module Stacks = RokkonStacks
module Evidence = PositionEvidence
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
type shadow = Fight.shadow

let boss = "Moko the Restless"
let shadowName = "Moko's Shadow"
let center: Compass.point = {x: -200.0, y: 0.0}
let directions = dict{"248": "back", "249": "left", "24A": "front", "24B": "right"}
let markerMatch: countedEffectMatch = {
  effectId: One("B9A"),
  count: Many(["248", "249", "24A", "24B"]),
}
let tetherMatch: tetherMatch = {id: One("0011")}
let positionTiming: Evidence.timing = {maxAgeMs: 1500.0, timeoutMs: 500.0}
let evidence: Evidence.options = {maxAgeMs: 1500.0}
let fleetingCast = "85C2"
let doubleCast = "85C8"

let myTether = (shadow: shadow, world: Input.world) =>
  shadow.tethers->Array.find(tether => world.player.matches(tether.targetId))
let markerFor = (markers: array<Fight.marker>, sourceId) =>
  markers->Array.find(marker => marker.id == sourceId)->Option.map(marker => marker.direction)
let lastMarker = (markers: array<Fight.marker>, sourceId) =>
  markers->Array.reduce(None, (last, marker) =>
    marker.id == sourceId ? Some(marker.direction) : last
  )

let groupTethers = (shadow: shadow, world, order): decision<state> =>
  switch shadow.tethers {
  | [first, second] if shadow.directions->Array.length == 2 =>
    let group = Stacks.stackType(world, [first.targetId, second.targetId], order)->Fight.groupKey
    switch myTether(shadow, world) {
    | None => {
        alerts: [
          authoredAlert(
            "unmarkedTether",
            ~options={durationMs: 4000.0, values: dict{"group": group}},
          ),
        ],
      }
    | Some(tether) =>
      switch markerFor(shadow.directions, tether.sourceId) {
      | None => {}
      | Some(direction) => {
          alerts: [
            authoredAlert(
              "groupTether",
              ~options={
                durationMs: 4000.0,
                severity: Alarm,
                values: dict{"direction": direction, "group": group},
              },
            ),
          ],
        }
      }
    }
  | _ => {}
  }

let sameArenaSide = (shadow: shadow, snapshot: Input.snapshot) =>
  switch (shadow.axis->Null.toOption, shadow.accursedEdge->Null.toOption) {
  | (Some(axis), Some(edge)) =>
    let (origin, edge, source) = switch axis {
    | X => (center.x, edge.x, snapshot.x)
    | Y => (center.y, edge.y, snapshot.y)
    }
    switch source {
    | Compass.Measured(value) => (edge -. origin) *. (value -. origin) >= 0.0
    | _ => false
    }
  | _ => false
  }

let soldierSafePosition = (point: Evidence.sample) => {
  let x = point.x -. center.x
  let y = point.y -. center.y
  let east = x > 0.0
  let north = y < 0.0
  if Math.abs(x) > Math.abs(y) {
    north ? east ? "SE" : "SW" : east ? "NE" : "NW"
  } else if east {
    north ? "SW" : "NW"
  } else if north {
    "SE"
  } else {
    "NE"
  }
}

let soldierPair = (shadow: shadow, world): decision<state> =>
  switch myTether(shadow, world) {
  | None => {}
  | Some(mine) =>
    let latest = shadow.directions->Array.slice(~start=4, ~end=shadow.directions->Array.length)
    switch markerFor(latest, mine.sourceId) {
    | Some(direction) if direction == "left" || direction == "right" =>
      switch latest->Array.filter(marker =>
        marker.id != mine.sourceId && marker.direction == direction
      ) {
      | [partner] =>
        switch shadow.tethers->Array.find(tether => tether.sourceId == partner.id) {
        | None => {}
        | Some(tether) =>
          let group =
            Stacks.stackType(world, [mine.targetId, tether.targetId], RolesPartners)->Fight.groupKey
          {
            alerts: [
              authoredAlert(
                "soldierTether",
                ~options={durationMs: 5000.0, values: dict{"direction": direction, "group": group}},
              ),
            ],
          }
        }
      | _ => {}
      }
    | _ => {}
    }
  }

let iaiGiriCleanup_updateState = ({state, event, nowMs}: context) => {
  let opening: Fight.opening = {
    kind: event.abilityId == fleetingCast ? Fleeting : Double,
    expiresAtMs: nowMs +. event.castTimeMs +. 2500.0,
  }
  {
    ...state,
    shadow: {
      ...state.shadow,
      opening: Null.make(opening),
      tethers: [],
      directions: [],
      accursedEdge: Null.null,
      axis: Null.null,
    },
  }
}
let iaiGiriTethers_updateState = ({state, event}: context) => {
  let tether: Fight.tether = {
    sourceId: event.sourceId,
    targetId: event.targetId,
    target: event.target,
  }
  let tethers =
    state.shadow.tethers
    ->Array.filter(other => other.sourceId != tether.sourceId)
    ->Array.concat([tether])
  {...state, shadow: {...state.shadow, tethers}}
}
let shadowDirections_updateState = ({state, event}: context) =>
  switch directions->Dict.get(event.count) {
  | None => state
  | Some(direction) =>
    let marker: Fight.marker = {id: event.targetId, direction}
    {
      ...state,
      shadow: {...state.shadow, directions: state.shadow.directions->Array.concat([marker])},
    }
  }
let accursedEdge_updateState = ({state, event}: context) => {
  let snapshot = event.targetSnapshot
  switch Input.point(snapshot.x, snapshot.y) {
  | None => state
  | Some(point) => {...state, shadow: {...state.shadow, accursedEdge: Null.make(point)}}
  }
}

let activeOpening = (kind: Fight.openingKind, {state, nowMs}: context) =>
  state.shadow.opening
  ->Null.toOption
  ->Option.mapOr(false, opening => opening.kind == kind && nowMs <= opening.expiresAtMs)
let fleetingIaiGiri_condition = activeOpening(Fight.Fleeting, _)
let fleetingIaiGiri_postRun = ({state, world}: context): decision<state> =>
  switch (state.shadow.tethers, state.shadow.directions) {
  | ([tether], [{direction}]) =>
    let alert = if world.player.matches(tether.targetId) {
      authoredAlert(
        "tetherOnYou",
        ~options={severity: Alarm, durationMs: 7000.0, values: dict{"direction": direction}},
      )
    } else {
      let player = tether.target == "" ? "???" : tether.target
      authoredAlert(
        "tetherOnPlayer",
        ~options={
          severity: Info,
          durationMs: 7000.0,
          values: dict{"direction": direction, "player": player},
        },
      )
    }
    {alerts: [alert]}
  | _ => {}
  }
let doubleShadowInitial_condition = (context: context) =>
  !context.state.shadow.soldiers && activeOpening(Fight.Double, context)
let doubleShadowInitial_postRun = ({state, world, context}: context) =>
  groupTethers(state.shadow, world, context.options.stackOrder)

type shadowCapture = {actor: Null.t<Evidence.reference>}
type shadowPosition = Input.query<state, shadowCapture>
let captureShadow = ({world, event}: shadowPosition) => {
  actor: world.actor(Some(event.targetId)).reference,
}
let requestPosition = ({world, capture}: shadowPosition) =>
  Evidence.missingPositionRequest(
    Input.positionWorld(world),
    [capture.actor],
    evidence,
    positionTiming,
  )
let targetPosition = ({world, capture, query}: shadowPosition) =>
  Evidence.sample(Input.positionWorld(world), capture.actor, evidence, query)

let oniClaw_postRun = (context: shadowPosition): decision<state> =>
  switch targetPosition(context)->Option.flatMap(point =>
    Compass.bearingRadians(center, {x: point.x, y: point.y})
  ) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(bearing) =>
    let state = context.state
    let direction = Input.direction4(bearing)
    let eastWest = direction == "E" || direction == "W"
    let axis = Null.make(eastWest ? Fight.Y : Fight.X)
    {
      state: {...state, shadow: {...state.shadow, axis}},
      alerts: [authoredAlert(eastWest ? "northSouth" : "eastWest", ~options=info)],
    }
  }

let edgeDistance = matchAbility([("85D8", #Far), ("85D9", #Near)])
let nearFarEdge_postRun = ({state, world, event}: context): decision<state> => {
  let tethered = Option.isSome(myTether(state.shadow, world))
  if !tethered && state.shadow.tethers->Array.length != 2 {
    {diagnostic: InsufficientEvidence}
  } else {
    let key = switch edgeDistance.require(event.abilityId) {
    | #Far => tethered ? "tetherNear" : "baitFar"
    | #Near => tethered ? "tetherFar" : "baitNear"
    }
    {alerts: [authoredAlert(key)]}
  }
}

let sharedSide = (markers: array<Fight.marker>) =>
  switch (markers->Array.get(2), markers->Array.get(3)) {
  | (Some(third), Some(fourth)) if third.direction == fourth.direction => Some(third.direction)
  | _ => None
  }

let secondShadowMark_condition = ({state, event, world}: context) =>
  !state.shadow.soldiers &&
  state.shadow.directions->Array.length > 2 &&
  (Option.isSome(sharedSide(state.shadow.directions)) ||
  myTether(state.shadow, world)->Option.mapOr(false, tether => tether.sourceId == event.targetId))
let secondShadowMark_postRun = ({state, event}: context): decision<state> =>
  switch sharedSide(state.shadow.directions)->Option.orElse(directions->Dict.get(event.count)) {
  | None => {}
  | Some(direction) => {
      alerts: [
        authoredAlert(
          "shadowThen",
          ~options={durationMs: 5500.0, severity: Info, values: dict{"direction": direction}},
        ),
      ],
    }
  }

let shadowBackTether_condition = ({state, event, world}: executionCheck<state, Input.world>) =>
  myTether(state.shadow, world)->Option.mapOr(false, tether => tether.sourceId == event.sourceId)
let shadowFollowup_condition = ({state, event, world}: context) =>
  switch myTether(state.shadow, world) {
  | Some(tether) => tether.sourceId == event.sourceId
  | None => sameArenaSide(state.shadow, event.sourceSnapshot)
  }
let shadowFollowup_postRun = ({state, event}: context): decision<state> =>
  switch lastMarker(state.shadow.directions, event.sourceId) {
  | Some(direction) => {alerts: [authoredAlert("shadowFollowup." ++ direction)]}
  | _ => {}
  }

let soldiersOfDeath_updateState = ({state}: context) => {
  ...state,
  shadow: {...state.shadow, soldiers: true},
}
let soldiersBlueAdd_postRun = (context: shadowPosition): decision<state> =>
  switch targetPosition(context) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(point) => {
      alerts: [authoredAlert(Compass.directionMessageKey(soldierSafePosition(point)))],
    }
  }
let soldiersShadowTether_condition = ({state}: context) =>
  state.shadow.soldiers && state.shadow.directions->Array.length > 4
let soldiersShadowTether_delayMs = ({state}: context) =>
  state.shadow.directions->Array.length == 8 ? 0.0 : 500.0
let soldiersShadowTether_postRun = ({state, world}: context) => soldierPair(state.shadow, world)

let rules = (idFor: CriterionActions.idFor) => [
  bindAbility({
    id: "iai-giri-cleanup",
    eventKind: StartsUsing,
    match: {abilityId: Many([fleetingCast, doubleCast])},
    suppressMs: Fixed(5000.0),
    updateState: iaiGiriCleanup_updateState,
  }),
  bindTether({
    id: "iai-giri-tethers",
    eventKind: Tether,
    match: tetherMatch,
    updateState: iaiGiriTethers_updateState,
  }),
  bindCountedEffect({
    id: "shadow-directions",
    eventKind: GainsEffect,
    match: markerMatch,
    updateState: shadowDirections_updateState,
  }),
  bindAbility({
    id: "accursed-edge",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("85DA"))},
    condition: Fight.isYou,
    updateState: accursedEdge_updateState,
  }),
  bindTether({
    id: "fleeting-iai-giri",
    eventKind: Tether,
    match: tetherMatch,
    condition: fleetingIaiGiri_condition,
    delayMs: Fixed(500.0),
    task: {cancelOn: {triggerId: One("iai-giri-cleanup")}},
    postRun: fleetingIaiGiri_postRun,
  }),
  bindTether({
    id: "double-shadow-initial",
    eventKind: Tether,
    match: tetherMatch,
    condition: doubleShadowInitial_condition,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: {triggerId: One("iai-giri-cleanup")}},
    postRun: doubleShadowInitial_postRun,
  }),
  bindCountedPosition({
    id: "oni-claw",
    eventKind: GainsEffect,
    match: {effectId: One("808"), count: One("257")},
    suppressMs: Fixed(1000.0),
    capture: captureShadow,
    request: requestPosition,
    postRun: oniClaw_postRun,
  }),
  bindAbility({
    id: "near-far-edge",
    eventKind: StartsUsing,
    match: {abilityId: Many(edgeDistance.keys), source: boss},
    postRun: nearFarEdge_postRun,
  }),
  bindCountedEffect({
    id: "second-shadow-mark",
    eventKind: GainsEffect,
    match: markerMatch,
    condition: secondShadowMark_condition,
    delayMs: Fixed(3000.0),
    suppressMs: Fixed(5000.0),
    postRun: secondShadowMark_postRun,
  }),
  onActionExecution(
    "shadow-back-tether",
    {abilityId: One("85C9"), source: shadowName},
    callout("relative.back", ~options={durationMs: 2000.0}),
    ~condition=shadowBackTether_condition,
    ~suppressMs=1000.0,
  ),
  bindAbility({
    id: "shadow-followup",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("85CA")), source: shadowName},
    condition: shadowFollowup_condition,
    suppressMs: Fixed(1000.0),
    postRun: shadowFollowup_postRun,
  }),
  bindAbility({
    id: "soldiers-of-death",
    eventKind: StartsUsing,
    match: {abilityId: One("8593"), source: boss},
    updateState: soldiersOfDeath_updateState,
  }),
  bindCountedPosition({
    id: "soldiers-blue-add",
    eventKind: GainsEffect,
    match: {effectId: One("808"), count: One("5E")},
    capture: captureShadow,
    request: requestPosition,
    postRun: soldiersBlueAdd_postRun,
  }),
  bindCountedEffect({
    id: "soldiers-shadow-tether",
    eventKind: GainsEffect,
    match: markerMatch,
    condition: soldiersShadowTether_condition,
    delayMs: Computed(soldiersShadowTether_delayMs),
    suppressMs: Fixed(5000.0),
    postRun: soldiersShadowTether_postRun,
  }),
]
