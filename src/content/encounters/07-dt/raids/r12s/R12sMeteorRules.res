open EncounterDefinition
module Fight = R12sState
module Meteor = R12sMeteor
module Rules = R12sRules
type context = Fight.context
type state = Fight.state
type guidanceContext = Fight.queried<Fight.guidance>
type announced = {announced: int}

let meteorField: RaidCollector.field<state, Meteor.state> = {
  read: state => state.meteor,
  write: (state, meteor) => {...state, meteor},
}
let meteorPattern = RaidCollector.onMemoryAdd(~id="meteor-pattern", ~field=meteorField, (
  state,
  event,
) =>
  switch (
    Meteor.elementOf(MemoryFields.memoryNpcId(event)),
    MemoryFields.memoryNumber(event, "PosX"),
  ) {
  | (Some(element), Some(x)) => Meteor.observeMeteor(state, element, x)
  | _ => state
  }
)
let meteorStatus = RaidCollector.onGain(
  ~id="meteor-status",
  ~field=meteorField,
  [("12A0", Meteor.gainPyretic), ("1044", Meteor.gainLight), ("D24", Meteor.gainDoom)],
)

let requestPosition = (state: Meteor.state, playerId, remainingMs) => {
  let timeoutMs = switch remainingMs {
  | Some(limit) => min(1000.0, limit)
  | None => 1000.0
  }
  switch playerId {
  | Some(id) if Meteor.known(state.pattern) && timeoutMs > 0.0 =>
    Some(PositionQueryFields.actors({actorIds: [id], maxAgeMs: 100.0, timeoutMs}))
  | _ => None
  }
}

let towerKey = (value: Meteor.towerAssignment) => (value :> string)
let directionKey = (value: Meteor.direction) => (value :> string)

let towerAssignment = (state: state, world: Fight.world) =>
  Meteor.towerAssignment(state.meteor, () => Fight.completeParty(world), world.player.matches)

let personalLightTowerGuidance_condition = (context: context) =>
  context.state.idyllic.vision->Null.toOption == Some(3) && Fight.isYou(context)
let personalLightTowerGuidance_postRun = _ => Rules.infoAlert("idyllicFireEarthTowerLater")
let lightTowerGuidance_rule = Rules.localEffect({
  id: "light-tower-guidance",
  eventKind: GainsEffect,
  match: {effectId: One("1044")},
  condition: ({state}: Fight.local<announced>) => state.idyllic.vision->Null.toOption == Some(3),
  delayMs: Fixed(100.0),
  task: {key: _ => "light-window", policy: KeepPending},
  initialLocalState: () => {announced: 0},
  postRun: ({state, world, localState}: Fight.local<announced>) =>
    if state.meteor.lightResistanceDown || localState.announced == 1 {
      None
    } else {
      switch towerAssignment(state, world) {
      | None => Some({diagnostic: InsufficientEvidence})
      | Some(assignment) =>
        let key = "idyllic" ++ towerKey(assignment) ++ "TowerLater"
        Some({localState: {announced: 1}, alerts: [authoredAlert(key, ~options=info)]})
      }
    },
})

let requestSelf = ({world, state}: guidanceContext) =>
  requestPosition(state.meteor, world.player.id, None)
let playerX = ({query, world}: guidanceContext) =>
  switch query->PositionQueryFields.positions {
  | Some([point]) if world.player.matches(point.actorId) => Some(point.x)
  | _ => None
  }
let earthAvoidance = (context: guidanceContext, durationMs): decision<state> => {
  let capture = context.capture
  switch Meteor.earthDirection(context.state.meteor, playerX(context)) {
  | None => {
      alerts: [
        authoredAlert(
          "meteorAvoidEarthPending",
          ~options={
            severity: Info,
            id: capture.id,
            expiresAtMs: capture.expiresAtMs,
          },
        ),
      ],
    }
  | Some(direction) => {
      alerts: [
        authoredAlert(
          "meteorAvoidEarth",
          ~options={
            severity: Info,
            id: capture.id,
            durationMs,
            values: dict{"direction": directionKey(direction)},
          },
        ),
      ],
    }
  }
}

let canCleanse = ({world}: guidanceContext) => world.player.hasCapability("cleanse")
let stoneThree_condition = (context: guidanceContext) =>
  !context.state.meteor.pyretic && !canCleanse(context)
let stoneThree_capture = ({nowMs, event}: guidanceContext) =>
  Fight.captureGuidance("stone-three", nowMs, event.castTimeMs)
let stoneThree_request = ({state, world, capture, nowMs}: guidanceContext) =>
  requestPosition(state.meteor, world.player.id, Some(capture.expiresAtMs -. nowMs))
let stoneThree_postRun = (context: guidanceContext) =>
  earthAvoidance(context, context.event.castTimeMs)

let doomCollectionDelayMs = 100.0
let doomDisplayDurationMs = 3000.0
let doomCleanse_condition = canCleanse
let doomCleanse_capture = ({nowMs}: guidanceContext) =>
  Fight.captureGuidance("doom-cleanse", nowMs, doomCollectionDelayMs +. doomDisplayDurationMs)
let doomCleanse_request = (context: guidanceContext) =>
  context.state.meteor.pyretic ? None : requestSelf(context)
let doomCleanse_postRun = (context: guidanceContext): decision<state> =>
  switch Meteor.cleanseGuidance(context.state.meteor, playerX(context)) {
  | None => Rules.insufficient
  | Some({messageKey, speechKey, target1, target2, direction}) =>
    let capture = context.capture
    let values = dict{"target1": target1, "target2": target2}
    let options: calloutOptions = {id: capture.id, severity: Info, speechKey, values}
    let options = switch direction {
    | None => {...options, expiresAtMs: capture.expiresAtMs}
    | Some(direction) =>
      values->Dict.set("direction", directionKey(direction))
      {...options, durationMs: doomDisplayDurationMs}
    }
    {alerts: [authoredAlert(messageKey, ~options)]}
  }
let missingDooms_condition = canCleanse
let missingDooms_guard = ({state}: guidanceContext) => Meteor.needsMissingDoomGuidance(state.meteor)
let missingDooms_capture = ({nowMs}: guidanceContext) =>
  Fight.captureGuidance("missing-dooms", nowMs, 3500.0)
let missingDooms_postRun = context => earthAvoidance(context, doomDisplayDurationMs)

type portentContext = {...EffectReminder.context<state>, context: Fight.configuration}
let portentDelay = ({event}: portentContext) => ReactionTiming.remaining(event.durationMs, 5300.0)
let personalPortent = ({event, world}: portentContext) => isEffectTarget({event, world})
let activePortent = ({event, world}: portentContext) =>
  EffectReminder.hasActiveEffect(world, EffectReminder.identity(event))
let warnPortent = ({event, context}: portentContext) =>
  Rules.infoAlert(Meteor.selfPortentKey(event.effectId, context.options.portentStrategy))
let needsBait = ({state}: portentContext) => state.meteor.lightResistanceDown
let warnBait = ({state, context}: portentContext) =>
  Rules.infoAlert(Meteor.baitPortentKey(state.meteor, context.options.portentStrategy))

let rules = [
  meteorPattern,
  meteorStatus,
  bindEffect({
    id: "personal-light-tower-guidance",
    eventKind: GainsEffect,
    match: {effectId: One("1044")},
    condition: personalLightTowerGuidance_condition,
    postRun: personalLightTowerGuidance_postRun,
  }),
  lightTowerGuidance_rule,
  bindPositionCast({
    id: "stone-three",
    eventKind: StartsUsing,
    match: {abilityId: One("B4F7"), source: "Lindwurm"},
    condition: stoneThree_condition,
    suppressMs: Fixed(1000.0),
    capture: stoneThree_capture,
    request: stoneThree_request,
    postRun: stoneThree_postRun,
  }),
  bindEffectPosition({
    id: "doom-cleanse",
    eventKind: GainsEffect,
    match: {effectId: One("D24")},
    condition: doomCleanse_condition,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(doomCollectionDelayMs),
    task: {key: _ => "doom-window", policy: KeepPending},
    capture: doomCleanse_capture,
    request: doomCleanse_request,
    postRun: doomCleanse_postRun,
  }),
  bindPositionExecution({
    id: "missing-dooms",
    eventKind: ActionExecution,
    match: {abilityId: One("B4F6")},
    condition: missingDooms_condition,
    suppressMs: Fixed(9999000.0),
    delayMs: Fixed(500.0),
    guard: missingDooms_guard,
    capture: missingDooms_capture,
    request: requestSelf,
    postRun: missingDooms_postRun,
  }),
  bindEffect({
    id: "portent-self",
    eventKind: GainsEffect,
    match: {effectId: Many(["129E", "129F"])},
    condition: personalPortent,
    delayMs: Computed(portentDelay),
    task: {policy: ReplacePending},
    guard: activePortent,
    postRun: warnPortent,
  }),
  bindEffect({
    id: "portent-baits",
    eventKind: GainsEffect,
    match: {effectId: Many(["129E", "129F"])},
    condition: needsBait,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(portentDelay),
    postRun: warnBait,
  }),
]
