open EncounterDefinition
module Compass = CompassGeometry

@unboxed type offset = Offset(float) | @as("closed") ClosedOffset
type sunbirds = {directions: dict<string>, parents: dict<string>}
type state = {
  markerOffset: Null.t<offset>,
  sunbirds: Null.t<sunbirds>,
  deathsToll: bool,
  deathsTollCalled: bool,
  plumeActions: array<string>,
}
type event = {
  ...ActionExecutions.fields,
  id: string,
  targetId: string,
  markerId: string,
  count: string,
  source: string,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
}
type player = {matches: string => bool}
type actor = {id: option<string>}
type world = {player: player, actor: string => actor}
type context = {state: state, event: event, world: world}

let direction8 = CompassGeometry.direction8
let rotate8 = CompassGeometry.rotate8
@val @scope("Number") external parseInt: (string, int) => float = "parseInt"
external executionFields: event => ActionExecutions.fields = "%identity"

let source = "Phoinix"
let firstBrightFire = Int.toFloat(0x4f)
let tetherIds = Many(["0039", "0001"])
let normalFlight = Map.fromArray([(0x6b, "E"), (0x6c, "W"), (0x6d, "S"), (0x6e, "N")])
let deathsToll = matchCounts([
  ("01", "deathsTollCardinals"),
  ("02", "deathsTollIntercardinals"),
  ("04", "deathsTollMiddle"),
])
let info = {severity: Info}
let plumeEffects = matchAbility([
  ("66BE", authoredAlert("global.getOut")),
  ("66C6", authoredAlert("global.getOut", ~options={severity: Alarm})),
  ("66CC", authoredAlert("stacksAfter", ~options=info)),
  ("66C8", authoredAlert("spreadAfter", ~options=info)),
  ("66C2", authoredAlert("global.stacks")),
  ("66C4", authoredAlert("global.spread")),
])
let initialState = () => {
  markerOffset: Null.null,
  sunbirds: Null.make({directions: Dict.make(), parents: Dict.make()}),
  deathsToll: false,
  deathsTollCalled: false,
  plumeActions: [],
}

let markerAlert = (state: state, marker) =>
  if marker >= firstBrightFire && marker < firstBrightFire +. 8.0 {
    let num = marker -. firstBrightFire +. 1.0
    Some(authoredAlert("brightFire")->withValues(dict{"num": Numeric(num)}))
  } else if marker == Int.toFloat(0x7a) {
    Some(authoredAlert("sunsPinion"))
  } else if marker >= 107.0 && marker <= 110.0 {
    normalFlight
    ->Map.get(Float.toInt(marker))
    ->Option.map(direction => {
      let direction = state.deathsToll ? rotate8(direction, 4.0) : direction
      authoredAlert("global.direction." ++ direction)
    })
  } else {
    None
  }

let headMarker = ({state, event, world}: context): decision<state> => {
  let current = state.markerOffset->Null.toOption
  switch current {
  | Some(ClosedOffset) => {}
  | _ =>
    let raw = parseInt(event.markerId, 16)
    let offset = switch current {
    | Some(Offset(offset)) => offset
    | _ => raw -. firstBrightFire
    }
    let next = Option.isNone(current) ? {...state, markerOffset: Null.make(Offset(offset))} : state
    let warning = world.player.matches(event.targetId) ? markerAlert(state, raw -. offset) : None
    switch warning {
    | Some(alert) => {state: next, alerts: [alert]}
    | None => {state: next}
    }
  }
}

let recordBird = ({state, event, world}: context) => {
  let actorId = world.actor(event.id).id
  switch (
    state.sunbirds->Null.toOption,
    actorId,
    Compass.measured(event.x),
    Compass.measured(event.y),
  ) {
  | (Some(sunbirds), Some(actorId), Some(x), Some(y)) =>
    switch Compass.bearingRadians({x: 100.0, y: 100.0}, {x, y}) {
    | None => state
    | Some(bearing) =>
      let directions = Dict.copy(sunbirds.directions)
      directions->Dict.set(actorId, direction8(bearing))
      {...state, sunbirds: Null.make({...sunbirds, directions})}
    }
  | _ => state
  }
}

let recordParent = ({state, event, world}: context) => {
  let sourceId = world.actor(event.sourceId).id
  let targetId = world.actor(event.targetId).id
  switch (state.sunbirds->Null.toOption, sourceId, targetId) {
  | (Some(sunbirds), Some(sourceId), Some(targetId)) =>
    let parents = Dict.copy(sunbirds.parents)
    parents->Dict.set(targetId, sourceId)
    {...state, sunbirds: Null.make({...sunbirds, parents})}
  | _ => state
  }
}

let personal = ({event, world}: context) => world.player.matches(event.targetId)

let warnBird = ({state, event, world}: context): decision<state> => {
  let sourceId = world.actor(event.sourceId).id
  switch (state.sunbirds->Null.toOption, sourceId) {
  | (Some(sunbirds), Some(sourceId)) =>
    let parent = sunbirds.parents->Dict.get(sourceId)
    switch sunbirds.directions->Dict.get(parent->Option.getOr(sourceId)) {
    | None => {diagnostic: InsufficientEvidence}
    | Some(direction) =>
      let cue = if Option.isNone(parent) {
        authoredAlert(
          "directSunbird",
          ~options={values: dict{"direction": rotate8(direction, 4.0)}},
        )
      } else {
        authoredAlert(
          "chainSunbird",
          ~options={values: dict{"direction": direction, "player": event.source}},
        )
      }
      // Consume the call only after evidence produces guidance. Stretches repeat the tether.
      {state: {...state, sunbirds: Null.null}, alerts: [cue]}
    }
  | _ => {}
  }
}

let sunbirdTriggers = [
  bindCombatant({
    id: "record-sunbird",
    eventKind: AddedCombatant,
    match: {npcBaseId: One("13635")},
    updateState: recordBird,
  }),
  bindTether({
    id: "record-sunbird-parent",
    eventKind: Tether,
    match: {id: tetherIds, source: "Sunbird"},
    updateState: recordParent,
  }),
  bindTether({
    id: "personal-sunbird-tether",
    eventKind: Tether,
    match: {id: tetherIds},
    condition: personal,
    postRun: warnBird,
  }),
]

let closeAdds = ({state}: context) => {
  // The first marker belongs to Bright Fire, before the add phase.
  let offset = state.markerOffset->Null.toOption->Option.getOr(ClosedOffset)
  {...state, sunbirds: Null.null, markerOffset: Null.make(offset)}
}

let plume = ({state, event}: context): decision<state> => {
  let execution = ActionExecutions.actionExecutionKey(executionFields(event))
  switch plumeEffects.get(event.abilityId) {
  | Some(alert) if !(state.plumeActions->Array.includes(execution)) => {
      state: {...state, plumeActions: state.plumeActions->Array.concat([execution])},
      alerts: [alert],
    }
  | _ => {}
  }
}
let trackDeathsToll = ({state}: context) => {...state, deathsToll: true}
let needsDeathsToll = (context: context) => !context.state.deathsTollCalled && personal(context)
let warnDeathsToll = ({state, event}: context): decision<state> =>
  switch deathsToll.get(event.count) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(assignment) => {
      state: {...state, deathsTollCalled: true},
      alerts: [authoredAlert(assignment, ~options=info)],
    }
  }

let rules =
  [
    bindMarkerObserver({
      id: "decode-overhead-marker",
      eventKind: HeadMarker,
      postRun: headMarker,
    }),
    onCast("scorched-exaltation", {abilityId: One("6706"), source}, aoe()),
    onCast(
      "darkened-fire",
      {abilityId: One("66B9"), source},
      callout("firePositions", ~options={severity: Info}),
    ),
    onCast("heat-of-condemnation", {abilityId: One("6700"), source}, callout("global.tankTethers")),
    onCast(
      "rotating-plume",
      {abilityId: Many(["66C0", "66CA"]), source},
      callout("rotatingPlume", ~options={severity: Info}),
    ),
    onCast(
      "outward-plume",
      {abilityId: Many(["66BE", "66C6"]), source},
      callout("outwardPlume", ~options={severity: Info}),
    ),
    bindAbility({
      id: "plume-effects",
      eventKind: ActionEffect,
      match: {abilityId: Many(plumeEffects.keys), source},
      postRun: plume,
    }),
    onCast("right-cinderwing", {abilityId: One("6702"), source}, goLeft()),
    onCast("left-cinderwing", {abilityId: One("6703"), source}, goRight()),
    onCast("flare-of-condemnation", {abilityId: One("66FB"), source}, callout("sidesAndSpread")),
    onCast("spark-of-condemnation", {abilityId: One("66FC"), source}, callout("middlePairs")),
  ]
  ->Array.concat(sunbirdTriggers)
  ->Array.concat([
    bindAbility({
      id: "end-add-phase-start",
      eventKind: StartsUsing,
      match: {abilityId: One("66E4"), source},
      updateState: closeAdds,
    }),
    bindAbility({
      id: "end-add-phase-effect",
      eventKind: ActionEffect,
      match: {abilityId: One("66E4"), source},
      updateState: closeAdds,
    }),
    onCast("dead-rebirth", {abilityId: One("66E4"), source}, bigAoe()),
    onCast("firestorms-of-asphodelos", {abilityId: One("66F0"), source}, bigAoe()),
    bindEffect({
      id: "observe-deaths-toll",
      eventKind: GainsEffect,
      match: {effectId: One("ACA")},
      updateState: trackDeathsToll,
    }),
    bindEffect({
      id: "personal-deaths-toll",
      eventKind: GainsEffect,
      match: {effectId: One("ACA")},
      condition: needsDeathsToll,
      delayMs: Fixed(15500.0),
      task: {policy: KeepPending},
      postRun: warnDeathsToll,
    }),
  ])

let encounter = define({
  id: "ew-raid-p3s",
  zoneId: Zone("3EF"),
  initialState,
  triggers: rules,
})
