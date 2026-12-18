open EncounterDefinition
open! TopState
module Rules = TopRules

// Each Cosmo Arrow lasts 14 seconds and the next round starts over a minute later.
let cosmoArrowDurationMs = 14000.0
let resetArrows = (state: alphaOmega) => {
  ...state,
  arrowCasters: [],
  lastArrowCastMs: Null.null,
  arrowInsideFirst: Null.null,
  nextArrowDodge: 0,
}
let currentArrowRound = (state: alphaOmega, nowMs) =>
  switch state.lastArrowCastMs->Null.toOption {
  | Some(last) if nowMs -. last < cosmoArrowDurationMs => state
  | _ => resetArrows(state)
  }

let alphaCosmoMemory_condition = ({world}: context) => world.player.isRole("tank")
let cosmoArrowOpen_updateState = ({state, nowMs}: context) => {
  ...state,
  alphaOmega: currentArrowRound(state.alphaOmega, nowMs),
}
let cosmoArrowCasters_updateState = ({state, event, nowMs}: context) => {
  let round = currentArrowRound(state.alphaOmega, nowMs)
  {
    ...state,
    alphaOmega: {
      ...round,
      lastArrowCastMs: Null.make(nowMs),
      arrowCasters: addUnique(round.arrowCasters, event.sourceId),
    },
  }
}
let cosmoArrowFirst_postRun = ({state}: context): Rules.decision => {
  let inside = state.alphaOmega.arrowCasters->Array.length == 2
  let key = inside ? "arrowInFirst" : "arrowOutFirst"
  {
    state: {
      ...state,
      alphaOmega: {...state.alphaOmega, arrowInsideFirst: Null.make(inside), nextArrowDodge: 1},
    },
    alerts: [authoredAlert(key, ~options={...Rules.info, durationMs: 7000.0})],
  }
}
let hasArrowOrder = ({state}: context) =>
  state.alphaOmega.arrowInsideFirst->Null.toOption->Option.isSome
let cosmoArrowWait_postRun = ({state}: context) =>
  Rules.infoAlert(
    state.alphaOmega.arrowInsideFirst->Null.toOption == Some(true) ? "arrowInWait" : "arrowOutWait",
  )
let cosmoArrowDodges_postRun = ({state}: context): Rules.decision => {
  let round = state.alphaOmega.nextArrowDodge + 1
  let inside = state.alphaOmega.arrowInsideFirst->Null.toOption == Some(true)
  let key = switch (inside, round) {
  | (true, 3) => Some("arrowOutWait")
  | (true, 5) => Some("arrowMoveAway")
  | (true, 6) | (false, 3 | 5) => Some("global.getIn")
  | (false, 4) => Some("arrowSidesOut")
  | _ => None
  }
  let next =
    round == 7 ? resetArrows(state.alphaOmega) : {...state.alphaOmega, nextArrowDodge: round}
  let durationMs = round == 3 && inside ? 5000.0 : 3000.0
  let alerts =
    key->Option.mapOr([], key => [authoredAlert(key, ~options={...Rules.info, durationMs})])
  {state: {...state, alphaOmega: next}, alerts}
}
let cosmoDive_postRun = ({world}: context) => {
  let key = world.player.isRole("tank") ? "cosmoDiveTank" : "cosmoDiveParty"
  Rules.alerts([authoredAlert(key, ~options={durationMs: 5000.0})])
}
let unlimitedWaveCannonCasters_updateState = ({state, event, nowMs}: context) => {
  let casters = switch state.alphaOmega.latestFlareCasts->Null.toOption {
  | Some(latest) if latest.atMs == nowMs => latest.casters
  | _ => []
  }
  let latestFlareCasts = Null.make({atMs: nowMs, casters: casters->Array.concat([event.sourceId])})
  {...state, alphaOmega: {...state.alphaOmega, latestFlareCasts}}
}

type flares = {firstCaster?: string, secondCaster?: string}
type flareContext = {...context, localState: flares}
type flareMember = {
  match: castMatch,
  preRun: flareContext => flares,
  delayMs?: float,
  request?: flareContext => option<PositionQueryFields.request>,
  postRun?: flareContext => Rules.decision,
}
type flareEvents = {@as("StartsUsing") startsUsing: array<flareMember>}
type round = {startOn: abilities}
type flareGroup = {id: string, eventGroup: string, round: round, events: flareEvents}
external bindFlare: flareGroup => trigger = "%identity"

let collectFlare = (state: flares, caster) =>
  switch (state.firstCaster, state.secondCaster) {
  | (None, _) => {firstCaster: caster}
  | (Some(first), None) if first != caster => {...state, secondCaster: caster}
  | _ => state
  }
let collectEarlierFlares = ({state, nowMs, localState}: flareContext) =>
  // A flare can arrive just before the opener at the same timestamp.
  switch state.alphaOmega.latestFlareCasts->Null.toOption {
  | Some(latest) if latest.atMs == nowMs => latest.casters->Array.reduce(localState, collectFlare)
  | _ => localState
  }
let flarePositions = ({localState}: flareContext) =>
  switch (localState.firstCaster, localState.secondCaster) {
  // The invisible casters can have inaccurate coordinates in the cast logs.
  | (Some(first), Some(second)) => Some(Rules.actorRequest([first, second]))
  | _ => None
  }
let flareBearing = (positions: array<PositionQueryFields.sample>, id) =>
  positions
  ->Array.find(sample => Some(sample.actorId) == id)
  ->Option.flatMap(sample => Compass.bearingRadians(center, {x: sample.x, y: sample.y}))
let rotate8 = CompassGeometry.rotate8
let flareDodge = ({localState, query}: flareContext) => {
  let positions = PositionQueryFields.positions(query)->Option.getOr([])
  switch (
    flareBearing(positions, localState.firstCaster),
    flareBearing(positions, localState.secondCaster),
  ) {
  | (Some(start), Some(follow)) =>
    let rotation = Math.sin(follow -. start)

    // Collinear origins do not identify the rotation.
    if Compass.absolute(rotation) < 0.001 {
      Rules.diagnostic(WaveCannonRotation)
    } else {
      let clockwise = rotation > 0.0
      let start = rotate8(Input.direction8(start), clockwise ? -1.0 : 1.0)
      let values = dict{"start": start, "rotation": clockwise ? "clockwise" : "counterclockwise"}
      Rules.alerts([
        authoredAlert("flareDodge", ~options={...Rules.info, durationMs: 10600.0, values}),
      ])
    }
  | _ => Rules.diagnostic(WaveCannonPositions)
  }
}
let unlimitedWaveCannonDodges = bindFlare({
  id: "unlimited-wave-cannon-dodges",
  eventGroup: "waveCannon",
  round: {startOn: One("unlimited-wave-cannon")},
  events: {
    startsUsing: [
      {
        match: {abilityId: One("7BAD"), source: alphaOmega},
        preRun: ({event, localState}) => collectFlare(localState, event.sourceId),
      },
      {
        match: {abilityId: One("7BAC"), source: alphaOmega},
        preRun: collectEarlierFlares,
        delayMs: 1500.0,
        request: flarePositions,
        postRun: flareDodge,
      },
    ],
  },
})

let rules = [
  bindTimelineCue({
    id: "flash-gale-tank-autos",
    on: {
      kind: TimelineCue,
      eventId: Many([
        "alpha-omega/main/flash-gale-1-11728",
        "alpha-omega/main/flash-gale-1-12070",
        "alpha-omega/main/flash-gale-1-12493",
        "alpha-omega/main/flash-gale-1-12832",
        "alpha-omega/main/flash-gale-1-13201",
      ]),
      beforeMs: 5500.0,
    },
    alert: authoredAlert("tankAutos", ~options={severity: Info}),
  }),
  bindTimelineCue({
    id: "wave-cannon-protean",
    on: {
      kind: TimelineCue,
      eventId: Many([
        "alpha-omega/main/wave-cannon-1-12360",
        "alpha-omega/main/wave-cannon-1-12699",
      ]),
      beforeMs: 6000.0,
    },
    alert: authoredAlert("protean", ~options={durationMs: 5000.0}),
  }),
  onCast(
    "alpha-cosmo-memory",
    {abilityId: One("7BA1"), source: alphaOmega},
    callout("tankLimit", ~options={severity: Alarm}),
    ~options={condition: alphaCosmoMemory_condition},
  ),
  bindAbility({
    id: "cosmo-arrow-open",
    eventKind: ActionEffect,
    match: {abilityId: One("7BA2"), source: alphaOmega},
    updateState: cosmoArrowOpen_updateState,
  }),
  bindAbility({
    id: "cosmo-arrow-casters",
    eventKind: StartsUsing,
    match: {abilityId: One("7BA3")},
    updateState: cosmoArrowCasters_updateState,
  }),
  bindAbility({
    id: "cosmo-arrow-first",
    eventKind: StartsUsing,
    match: {abilityId: One("7BA3")},
    delayMs: Fixed(100.0),
    suppressMs: Fixed(5000.0),
    postRun: cosmoArrowFirst_postRun,
  }),
  bindAbility({
    id: "cosmo-arrow-wait",
    eventKind: ActionEffect,
    match: {abilityId: One("7BA3")},
    condition: hasArrowOrder,
    suppressMs: Fixed(5000.0),
    postRun: cosmoArrowWait_postRun,
  }),
  bindAbility({
    id: "cosmo-arrow-dodges",
    eventKind: ActionEffect,
    match: {abilityId: One("7BA4"), source: alphaOmega},
    condition: hasArrowOrder,
    suppressMs: Fixed(1000.0),
    postRun: cosmoArrowDodges_postRun,
  }),
  bindAbility({
    id: "cosmo-dive",
    eventKind: StartsUsing,
    match: {abilityId: One("7BA6"), source: alphaOmega},
    postRun: cosmoDive_postRun,
  }),
  onCast(
    "unlimited-wave-cannon",
    {abilityId: One("7BAC"), source: alphaOmega},
    callout("baitMiddle"),
  ),
  bindAbility({
    id: "unlimited-wave-cannon-casters",
    eventKind: StartsUsing,
    match: {abilityId: One("7BAD"), source: alphaOmega},
    updateState: unlimitedWaveCannonCasters_updateState,
  }),
  unlimitedWaveCannonDodges,
  bindAbility({
    id: "wave-cannon-wild-charge",
    eventKind: StartsUsing,
    match: {abilityId: One("7BA9"), source: alphaOmega},
    delayMs: Fixed(5000.0),
    alert: authoredAlert("lineCharge"),
  }),
  onCast("cosmo-meteor", {abilityId: One("7BB0"), source: alphaOmega}, callout("baitMiddle")),
]
