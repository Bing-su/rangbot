open EncounterDefinition
module Data = ZeleniaExtremeState
module Compass = CompassGeometry

type escelonEffect = {count: string}
type configuration = {options: {escelonsFall: string}}
type escelonContext = {
  state: Data.state,
  event: escelonEffect,
  context: configuration,
  world: Data.world,
  nowMs: float,
}
type playerContext = {world: Data.world}

let boss = "Zelenia"
let initialState = Data.initialState
let settings = ZeleniaExtremeSettings.settings
let info = {severity: Info}
let baitEffects: countedEffectMatch = {effectId: One("B9A"), count: Many(["2F6", "2F7"])}
let phaseByAbility = matchAbility([
  ("A8B5", Data.Adds),
  ("A8CD", Data.Phase2),
  ("A8B9", Data.Bloom1),
  ("AA14", Data.Bloom2),
  ("AA15", Data.Bloom3),
  ("AA16", Data.Bloom4),
  ("AA17", Data.Bloom5),
  ("AA18", Data.Bloom6),
])

let trackPhase = ({state, event}: Data.castContext) =>
  switch phaseByAbility.get(event.abilityId) {
  | Some(phase) if phase != state.phase => {
      ...state,
      phase,
      bloom4Half: Null.null,
      chakram: Null.null,
      bloom5Directions: Null.null,
      bloom6Rose: Null.null,
    }
  | _ => state
  }

let phaseRule = CastActionGroup.bind({
  id: "phase",
  eventGroup: "phase",
  match: {abilityId: Many(phaseByAbility.keys)},
  suppressMs: Fixed(5000.0),
  events: {cast: {updateState: trackPhase}, effect: {updateState: trackPhase}},
})

let firstBait = (bait, strategy, role) =>
  switch (strategy, role) {
  | ("none", _) | (_, None) => Data.baitKey(bait)
  | ("dpsIn", Some(role)) => role == "dps" ? "in" : "out"
  | (strategy, Some(role)) =>
    let baiting = (role == "dps") == (strategy == "dpsFirst")
    baiting == (bait == Data.Near) ? "in" : "out"
  }

let waitingForBait = ({state, nowMs}: escelonContext) =>
  state.baits->Array.length < 2 || nowMs >= state.baitsUntilMs
let warnEscelon = ({state, event, context, world, nowMs}: escelonContext): decision<Data.state> => {
  let bait = event.count == "2F6" ? Data.Near : Data.Far
  let first = nowMs < state.baitsUntilMs ? state.baits->Array.get(0) : None
  switch first {
  | None => {state: {...state, baits: [bait], baitsUntilMs: nowMs +. 30000.0}}
  | Some(first) =>
    let start = firstBait(first, context.options.escelonsFall, world.player.role())
    let key = first == bait ? "swapAfterFirstAndThird" : "swapAfterSecond"
    {
      state: {...state, baits: [first, bait]},
      alerts: [
        authoredAlert(key, ~options={...info, durationMs: 19000.0, values: dict{"start": start}}),
      ],
    }
  }
}

let personalShock = ({state, event, world}: Data.markerContext) =>
  state.phase == Phase1 && world.player.matches(event.targetId)

let warnPowerBreak = ({event}: Data.castContext): decision<Data.state> =>
  switch event.heading->Compass.measured {
  | None => {diagnostic: InsufficientEvidence}
  | Some(heading) =>
    let facesSouth =
      Math.abs(Float.mod(Math.round(2.0 -. 2.0 *. heading /. Compass.pi), 4.0)) == 2.0
    let cleavesEast = (event.abilityId == "A8B0") != facesSouth
    {alerts: [authoredAlert(cleavesEast ? "west" : "east", ~options=info)]}
  }

let warnSpecter = ({world}: playerContext): decision<Data.state> => {
  let cue = world.player.isRole("tank")
    ? authoredAlert("global.tankTethers")
    : authoredAlert("avoidTankTethers", ~options=info)
  {alerts: [cue]}
}

let rules = [
  phaseRule,
  bindCountedEffect({
    id: "escelon-bait",
    eventKind: GainsEffect,
    match: baitEffects,
    condition: waitingForBait,
    postRun: warnEscelon,
  }),
  onCast("thorned-catharsis", {abilityId: One("A89E"), source: boss}, aoe()),
  bindMarker({
    id: "shock-tower",
    eventKind: HeadMarker,
    match: {markerId: One("0244")},
    condition: personalShock,
    alert: authoredAlert("donutTower", ~options={severity: Info}),
  }),
  bindMarker({
    id: "shock-spread",
    eventKind: HeadMarker,
    match: {markerId: One("0245")},
    condition: isTarget,
    response: spread(),
  }),
  bindMarker({
    id: "shock-move",
    eventKind: HeadMarker,
    match: {markerId: One("0245")},
    condition: isTarget,
    delayMs: Fixed(7000.0),
    alert: authoredAlert("global.move", ~options={severity: Info}),
  }),
  bindMarker({
    id: "bloom-4-stack",
    eventKind: HeadMarker,
    match: {markerId: One("0255")},
    alert: authoredAlert("supportDpsStacks", ~options={severity: Info}),
  }),
  bindAbility({
    id: "power-break",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A8B0", "A8B1"]), source: "Zelenia's Shade"},
    postRun: warnPowerBreak,
  }),
  bindAbility({
    id: "specter-of-the-lost",
    eventKind: StartsUsing,
    match: {abilityId: One("A89F"), source: boss},
    postRun: warnSpecter,
  }),
  bindAbility({
    id: "stock-break",
    eventKind: StartsUsing,
    match: {abilityId: One("A8D5"), source: boss},
    alert: authoredAlert("stackFive", ~options={severity: Info}),
  }),
  bindAbility({
    id: "blessed-barricade",
    eventKind: StartsUsing,
    match: {abilityId: One("A8B5"), source: boss},
    alert: authoredAlert("barricadeSides", ~options={severity: Info}),
  }),
  bindMarker({
    id: "spearpoint-push",
    eventKind: HeadMarker,
    match: {markerId: One("0017")},
    condition: isTarget,
    alert: authoredAlert("swordOut", ~options={severity: Info}),
  }),
  bindAbility({
    id: "perfumed-quietus",
    eventKind: StartsUsing,
    match: {abilityId: One("A8CD"), source: boss},
    delayMs: Fixed(3900.0),
    response: bigAoe(),
  }),
  bindAbility({
    id: "bloom-4-thorns",
    eventKind: StartsUsing,
    match: {abilityId: One("A8C3")},
    alert: authoredAlert("bloom4Thorns", ~options={severity: Info}),
  }),
]->Array.concat(ZeleniaExtremeBlooms.rules)

let encounter = define({
  id: "dt-trial-zelenia-ex",
  zoneId: Zone("4F7"),
  settings,
  initialState,
  triggers: rules,
})
