open EncounterDefinition
module Data = CloudOfDarknessState
module Evidence = PositionEvidence

type state = Data.state
type player = {
  reference: Null.t<Evidence.reference>,
  matchesReference: Null.t<Evidence.reference> => bool,
  matches: string => bool,
  hasCapability: string => bool,
  isRole: string => bool,
}
type playerWorld = {player: player}
type targetedState = {...targetContext, state: state}
type evidenceWorld = {
  ...Evidence.world,
  player: player,
}
type playerCapture = {player: Null.t<Evidence.reference>}
type placement = {
  state: state,
  world: evidenceWorld,
  capture: playerCapture,
  query: option<Evidence.outcome>,
}
type cast = {
  x?: CompassGeometry.logCoordinate,
  sourceId: string,
  targetId: string,
  abilityId: string,
}
type tileCast = {
  event: cast,
  state: state,
  world: playerWorld,
  capture: playerCapture,
  nowMs: float,
}
type artMarker = {targetId: string, markerId: string}
type markerContext = {event: artMarker, state: state}
type markerTarget = {target: string}
external bindMarkerTarget: decisionRule<markerEvent, markerTarget, 'context, 'state> => trigger =
  "%identity"

external evidenceView: evidenceWorld => Evidence.world = "%identity"

let boss = Data.boss
let info = Data.info
let shadow = "Stygian Shadow"
let thirdArtMatch: castMatch = {abilityId: Many(["9E20", "9E23"]), source: shadow}
let artMarkers = Map.fromArray([
  ("00EF", Data.RightSwipe),
  ("00F0", Data.LeftSwipe),
  ("00F1", Data.Stacks),
  ("00F2", Data.Protean),
])

let positionSide = (x: float): option<Data.side> =>
  if x == 0.0 || x == 100.0 {
    None
  } else {
    Some(x < 100.0 ? LowX : HighX)
  }

let sameOuterSide = ({event, state, world}: tileCast) => {
  switch state.playerSide->Null.toOption {
  | Some(location) if state.outerDarkness =>
    Some(location.side) == event.x->CompassGeometry.measured->Option.flatMap(positionSide) &&
      world.player.matchesReference(Null.make(location.player))
  | _ => false
  }
}

let tileEvidence = (state: state): Evidence.options => {
  maxAgeMs: 1000.0,
  notBeforeMs: state.sideInvalidatedAt,
}

let locatePlayer = ({state, world, capture, query}: placement): decision<state> => {
  let sample = Evidence.sample(evidenceView(world), capture.player, tileEvidence(state), query)
  let side = sample->Option.flatMap(sample => positionSide(sample.x))
  let playerSide = switch (capture.player->Null.toOption, side) {
  | (Some(player), Some(side)) => Null.make({Data.player, side})
  | _ => Null.null
  }
  {state: {...state, playerSide}}
}

let collectArt = ({event, state}: markerContext) => {
  let steps = state.arts->Dict.get(event.targetId)->Option.getOr([])
  switch artMarkers->Map.get(event.markerId) {
  | Some(step) if steps->Array.length < 3 =>
    let arts = Dict.copy(state.arts)
    arts->Dict.set(event.targetId, steps->Array.concat([step]))
    {...state, arts}
  | _ => state
  }
}

let artLabel = (arts, index) => arts->Array.get(index)->Option.mapOr("unknown", Data.artKey)

let thirdArt = (id, delayMs, postRun) =>
  bindPositionCast({
    id,
    eventKind: StartsUsing,
    match: thirdArtMatch,
    condition: sameOuterSide,
    capture: ({world}: tileCast): playerCapture => {player: world.player.reference},
    guard: ({world, capture}: tileCast) => world.player.matchesReference(capture.player),
    delayMs: Fixed(delayMs),
    postRun,
  })

let outerDarkness = (id, eventKind, outerDarkness) =>
  bindEffect({
    id,
    eventKind,
    match: {effectId: One("1052")},
    condition: ({event, world}: targetedState) => isTarget({event, world}),
    updateState: ({state}: targetedState) => {...state, outerDarkness},
  })

let rules = [
  outerDarkness("outer-darkness-gain", GainsEffect, true),
  outerDarkness("outer-darkness-lose", LosesEffect, false),
  bindPositionCast({
    id: "tile-side",
    eventKind: ActionEffect,
    match: {abilityId: Many(["9E08", "9E2E"])},
    suppressMs: Fixed(1000.0),
    task: {cancelOn: {triggerId: One("looming-chaos")}},
    capture: ({world}: placement): playerCapture => {player: world.player.reference},
    request: ({world, state, capture}: placement) =>
      Evidence.missingPositionRequest(
        evidenceView(world),
        [capture.player],
        tileEvidence(state),
        {maxAgeMs: 1000.0, timeoutMs: 750.0},
      ),
    postRun: locatePlayer,
  }),
  bindCombatant({
    id: "atomos",
    eventKind: AddedCombatant,
    match: {npcNameId: One("13626")},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("killAdds", ~options=info),
  }),
  bindAbility({
    id: "particle-concentration",
    eventKind: ActionEffect,
    match: {abilityId: One("9E18"), source: boss},
    alert: authoredAlert("global.getTowers", ~options={...info, durationMs: 6000.0}),
  }),
  bindAbility({
    id: "ghastly-gloom",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9E09", "9E0B"]), source: boss},
    postRun: ({event}: tileCast) => {
      alerts: [authoredAlert(event.abilityId == "9E09" ? "corners" : "global.getUnder")],
    },
  }),
  bindAbility({
    id: "shadow-flood",
    eventKind: StartsUsing,
    match: {abilityId: One("9E37"), source: shadow},
    condition: (context: tileCast) =>
      sameOuterSide(context) && context.world.player.hasCapability("silence"),
    alert: authoredAlert("interruptShadow"),
  }),
  bindAbility({
    id: "chaos-condensed-particle-beam",
    eventKind: StartsUsing,
    match: {abilityId: One("9E0D"), source: boss},
    alert: authoredAlert("global.stackMarker"),
  }),
  onCast("diffusive-force-particle-beam", {abilityId: One("9E10"), source: boss}, spread()),
  bindAbility({
    id: "active-pivot-particle-beam",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9E13", "9E15"]), source: boss},
    postRun: ({event}: tileCast) => {
      let key = event.abilityId == "9E13" ? "rotateClockwise" : "rotateCounterclockwise"
      {alerts: [authoredAlert(key, ~options=info)]}
    },
  }),
  onCast("curse-of-darkness", {abilityId: One("9E33"), source: shadow}, aoe()),
  onGainsEffect(
    "curse-of-darkness-laser",
    {effectId: One("953")},
    ~condition=isEffectTarget,
    ~delayMs=Computed(effectLeadTime(3000.0, _)),
    authoredAlert("faceLaserOut"),
  ),
  bindAbility({
    id: "excruciate",
    eventKind: StartsUsing,
    match: {abilityId: One("9E36"), source: shadow},
    condition: (context: tileCast) =>
      context.world.player.matches(context.event.targetId) || sameOuterSide(context),
    response: tankCleave(),
  }),
  bindAbility({
    id: "phaser",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9E2F", "9E30"]), source: shadow},
    condition: sameOuterSide,
    postRun: ({event}: tileCast) => {
      let key = event.abilityId == "9E2F" ? "sidesThenMiddle" : "middleThenSides"
      {alerts: [authoredAlert(key, ~options=info)]}
    },
  }),
  bindMarker({
    id: "evil-seed",
    eventKind: HeadMarker,
    match: {markerId: One("0227")},
    condition: isTarget,
    alert: authoredAlert("placeBramble", ~options=info),
  }),
  bindEffect({
    id: "thorny-vine",
    eventKind: GainsEffect,
    match: {effectId: One("1BD")},
    condition: isTarget,
    alert: authoredAlert("breakChains", ~options=info),
  }),
  bindMarkerTarget({
    id: "third-art-telegraph",
    eventKind: HeadMarker,
    match: {target: shadow},
    updateState: collectArt,
  }),
  thirdArt("third-art-initial", 2000.0, ({event, state}: tileCast) => {
    let arts = state.arts->Dict.get(event.sourceId)->Option.getOr([])
    {
      alerts: [
        authoredAlert(
          "thirdArtStart",
          ~options={
            ...info,
            values: dict{"first": artLabel(arts, 0)},
          },
        ),
      ],
    }
  }),
  thirdArt("third-art-order", 7500.0, ({event, state}: tileCast) => {
    let arts = state.arts->Dict.get(event.sourceId)->Option.getOr([])
    {
      alerts: [
        authoredAlert(
          "thirdArtOrder",
          ~options={
            values: dict{
              "first": artLabel(arts, 0),
              "second": artLabel(arts, 1),
              "third": artLabel(arts, 2),
            },
          },
        ),
      ],
    }
  }),
  bindAbility({
    id: "third-art-cleanup",
    eventKind: ActionEffect,
    match: thirdArtMatch,
    updateState: ({event, state}: tileCast) => {
      let arts = Dict.copy(state.arts)
      arts->Dict.set(event.sourceId, [])
      {...state, arts}
    },
  }),
  bindAbility({
    id: "looming-chaos",
    eventKind: StartsUsing,
    match: {abilityId: One("A2CB"), source: boss},
    updateState: ({state, nowMs}: tileCast) => {
      ...state,
      playerSide: Null.null,
      sideInvalidatedAt: nowMs,
    },
    alert: authoredAlert("playerSwaps", ~options=info),
  }),
  bindAbility({
    id: "looming-chaos-enmity",
    eventKind: ActionEffect,
    match: {abilityId: One("A2CB"), source: boss},
    condition: ({world}: tileCast) => world.player.isRole("tank"),
    delayMs: Fixed(3000.0),
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("provokeBoss"),
  }),
  bindMarker({
    id: "feint-particle-beam",
    eventKind: HeadMarker,
    match: {markerId: One("00C5")},
    condition: isTarget,
    alert: authoredAlert("chasingAoeOnYou"),
  }),
]
