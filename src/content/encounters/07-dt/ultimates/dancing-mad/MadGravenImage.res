open EncounterDefinition
open! MadState
module Rules = MadRules
open MadPhase

let tetherKind = (count, x): imageTether =>
  switch count {
  | 1 if x > 99.0 && x < 101.0 => Pulse
  | 2 if x > 101.0 && x < 103.0 => Gravitas
  | 2 if x > 125.0 => Vitrophyre
  | 3 if x < 100.0 => Indulgent
  | 3 if x > 106.0 && x < 108.0 => Idyllic
  | _ => Unknown
  }
let tetherAction = kind =>
  switch kind {
  | Pulse => Some("BAA9")
  | Gravitas => Some("BAAC")
  | Vitrophyre => Some("BAB0")
  | Indulgent => Some("BAB5")
  | Idyllic => Some("BAB6")
  | Unknown => None
  }

type tetherCapture = {actor: actorReference, round: int}
let imageTetherRole = ({capture, state, world}: captured<tetherCapture>) =>
  switch capture.actor->Null.toOption {
  | Some(actor) =>
    let current = world.actor(Some(actor.id))
    switch state.image.placements->Dict.get(actor.id) {
    | Some(placement)
      if current.matchesReference(capture.actor) &&
      current.matchesReference(Null.make(placement.actor)) =>
      tetherKind(capture.round, placement.x)
    | _ => Unknown
    }
  | None => Unknown
  }
let tetherCallout = kind =>
  switch kind {
  | Pulse => "global.knockback"
  | Gravitas => "imagePuddleMiddle"
  | Vitrophyre => "imagePuddleSpread"
  | Indulgent => "imageConfuseTether"
  | Idyllic => "imageSleepTether"
  | Unknown => "imageTetherOnYou"
  }
let imageRound = (state: state) =>
  hasOnlyIceTell(state.magic) ? max(2, state.image.count) : state.image.count
let captureImageTether = ({event, state, world}: captured<tetherCapture>): tetherCapture => {
  actor: world.actor(Some(event.sourceId)).reference,
  round: imageRound(state),
}
let personalTether = ({event, state, world}: captured<tetherCapture>) =>
  state.phase == P1 && world.player.matches(event.targetId)
let gravenImagePersonalTether_postRun = (
  {capture, state} as context: captured<tetherCapture>,
): option<Rules.decision> =>
  if capture.round != imageRound(state) {
    None
  } else {
    let tether = imageTetherRole(context)
    let next = {...state, image: {...state.image, tether: Null.make(tether)}}
    if capture.round != 1 && capture.round != 3 {
      Some({state: next})
    } else {
      let durationMs = capture.round == 1 ? 7000.0 : 5500.0
      let alert = authoredAlert(tetherCallout(tether), ~options={...Rules.info, durationMs})
      Some({state: next, alerts: [alert]})
    }
  }
let gravenImageIceTether_condition = ({state} as context: captured<tetherCapture>) =>
  personalTether(context) && imageRound(state) == 2 && hasOnlyIceTell(state.magic)
let gravenImageIceTether_postRun = context =>
  Rules.alerts([
    authoredAlert(
      tetherCallout(imageTetherRole(context)),
      ~options={...Rules.info, durationMs: 6000.0},
    ),
  ])
let gravenImageTetherReminder_condition = ({state} as context: captured<tetherCapture>) =>
  personalTether(context) && state.image.count == 3
let gravenImageTetherReminder_postRun = context =>
  Rules.alerts([
    authoredAlert(tetherCallout(imageTetherRole(context)), ~options={durationMs: 4000.0}),
  ])

let revoltingRuinCleave_postRun = ({event, world}: context) =>
  if world.player.matches(event.targetId) {
    Rules.alert("global.tankCleaveOnYou")
  } else {
    switch world.player.role() {
    | Some("tank" | "healer") if event.target != "" =>
      Rules.alerts([
        authoredAlert("imageCleaveOnPlayer", ~options={values: dict{"player": event.target}}),
      ])
    | _ => Rules.alert("global.avoidTankCleaves")
    }
  }
let gravenImageRound_updateState = ({state}: context) => {
  ...state,
  image: {...state.image, count: state.image.count + 1},
}
let gravenImageSecondRoundRecovery_condition = ({state} as context: context) =>
  inP1(context) && state.image.count < 2
let gravenImageSecondRoundRecovery_updateState = ({state}: context) => {
  ...state,
  image: {...state.image, count: 2},
}
let gravenImagePlacements_condition = ({event} as context: context) =>
  inP1(context) && event.id->String.startsWith("4")
let gravenImagePlacements_updateState = ({event, state, world}: context) =>
  switch (world.actor(Some(event.id)).reference->Null.toOption, event.x) {
  | (Some(actor), Compass.Measured(x)) =>
    let placements = Input.collect(state.image.placements, actor.id, {actor, x})
    {...state, image: {...state.image, placements}}
  | _ => state
  }
let gravenImageTetherResolved_updateState = ({event, state}: context) =>
  switch state.image.tether->Null.toOption {
  | Some(kind) if kind == Unknown || tetherAction(kind) == Some(event.abilityId) => {
      ...state,
      image: {...state.image, tether: Null.null},
    }
  | _ => state
  }
let waveCannonTargets_updateState = ({event, state, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(target) if !(state.image.cannonTargets->Array.includes(target)) => {
      ...state,
      image: {...state.image, cannonTargets: state.image.cannonTargets->Array.concat([target])},
    }
  | _ => state
  }
let waveCannonTowers_postRun = ({state, world}: context) => {
  let targets = state.image.cannonTargets
  if targets->Array.some(world.player.matches) {
    targets->Array.length > 4
      ? Rules.infoAlert("waveCannonExtraTower")
      : Rules.alert("waveCannonAvoidTowers")
  } else {
    let key =
      world.player.id->Option.isSome && targets->Array.length >= 4
        ? "global.getTowers"
        : "waveCannonCheckTowers"
    Rules.alert(key)
  }
}
let vitrophyreMovement_postRun = ({state}: context) =>
  Rules.alert(
    state.image.tether->Null.toOption == Some(Vitrophyre)
      ? "imageSpreadPuddles"
      : "imageAvoidTethers",
  )

let rules = [
  bindMarker({
    id: "revolting-ruin-cleave",
    eventKind: HeadMarker,
    match: {markerId: One("00DA")},
    condition: inP1,
    postRun: revoltingRuinCleave_postRun,
  }),
  bindAbility({
    id: "graven-image-round",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BCF2")},
    condition: inP1,
    updateState: gravenImageRound_updateState,
  }),
  bindAbility({
    id: "graven-image-second-round-recovery",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BA95")},
    condition: gravenImageSecondRoundRecovery_condition,
    updateState: gravenImageSecondRoundRecovery_updateState,
  }),
  observeActor({
    id: "graven-image-placements",
    eventKind: ActorSetPos,
    condition: gravenImagePlacements_condition,
    updateState: gravenImagePlacements_updateState,
  }),
  bindPositionTetherDecision({
    id: "graven-image-personal-tether",
    eventKind: Tether,
    match: {id: One("002D")},
    condition: personalTether,
    capture: captureImageTether,
    delayMs: Fixed(100.0),
    task: {cancelOn: endKefkaPhase},
    postRun: gravenImagePersonalTether_postRun,
  }),
  bindPositionTether({
    id: "graven-image-ice-tether",
    eventKind: Tether,
    match: {id: One("002D")},
    condition: gravenImageIceTether_condition,
    capture: captureImageTether,
    delayMs: Fixed(2000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: gravenImageIceTether_postRun,
  }),
  bindPositionTether({
    id: "graven-image-tether-reminder",
    eventKind: Tether,
    match: {id: One("002D")},
    condition: gravenImageTetherReminder_condition,
    capture: captureImageTether,
    delayMs: Fixed(5600.0),
    task: {cancelOn: endKefkaPhase},
    postRun: gravenImageTetherReminder_postRun,
  }),
  bindAbility({
    id: "graven-image-tether-resolved",
    eventKind: ActionEffect,
    match: {source: image, abilityId: Many(["BAA9", "BAAC", "BAB0", "BAB5", "BAB6"])},
    condition: inP1,
    updateState: gravenImageTetherResolved_updateState,
  }),
  bindAbility({
    id: "wave-cannon-targets",
    eventKind: ActionEffect,
    match: {source: image, abilityId: One("BAA8")},
    condition: inP1,
    updateState: waveCannonTargets_updateState,
  }),
  bindAbility({
    id: "wave-cannon-towers",
    eventKind: ActionEffect,
    match: {source: image, abilityId: One("BAA8")},
    condition: inP1,
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: waveCannonTowers_postRun,
  }),
  bindAbility({
    id: "vitrophyre-movement",
    eventKind: ActionEffect,
    match: {source: image, abilityId: One("BAAC")},
    condition: inP1,
    suppressMs: Fixed(1000.0),
    postRun: vitrophyreMovement_postRun,
  }),
  onCast("light-of-judgment", {source: kefka, abilityId: One("C622")}, bigAoe()),
  bindAbility({
    id: "hyperdrive-tankbuster",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("C622")},
    delayMs: Computed(Rules.beforeCastEnds(2000.0)),
    task: {cancelOn: endKefkaPhase},
    response: tankBuster(),
  }),
]
