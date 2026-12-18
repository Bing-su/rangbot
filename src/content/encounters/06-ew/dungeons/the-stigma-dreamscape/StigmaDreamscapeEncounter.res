open EncounterDefinition

type state = {stigmaActorId: Null.t<string>}
type stateContext = {state: state}
type sourceEvent = {sourceId: string}
type engageContext = {event: sourceEvent}
type markerEvent = {markerId: string, targetId: string}
type sniperContext = {event: markerEvent, world: targetWorld}
type actor = {matches: string => bool}
type world = {actor: string => actor}
type defeatedContext = {event: targetEvent, state: state, world: world}
type removedEvent = {id: string}
type removedContext = {event: removedEvent, state: state, world: world}
type defeatedMatch = {target: string}
type removedMatch = {name: string}
type exitHandler<'match, 'context> = {
  match: 'match,
  condition: 'context => bool,
  updateState: unit => state,
}
type exitEvents = {
  @as("WasDefeated") defeated: exitHandler<defeatedMatch, defeatedContext>,
  @as("RemovedCombatant") removed: exitHandler<removedMatch, removedContext>,
}
type exitRule = {id: string, eventGroup: string, events: exitEvents}
external bindExit: exitRule => trigger = "%identity"

type spawn = {x: CompassGeometry.logCoordinate}
type spawnContext = {event: spawn, state: state}
type castEvent = {abilityId: string, castTimeMs: float}
type castContext = {event: castEvent}

let forcedMarch = ForcedMarch.effectIds
let omegaCast = castFrom("Proto-Omega")
let lambdaCast = castFrom("Arch-Lambda")
let stigma = "Stigma-4"
let stigmaCast = castFrom(stigma)
let frameCast = castFrom("Omega Frame")
let info = {severity: Info}
let sniperMarkers = matchMarkers([("004F", 1.0), ("0050", 2.0), ("0051", 3.0), ("0052", 4.0)])
let initialState = (): state => {stigmaActorId: Null.null}

let electricSlide = context => {
  let target = classifyTarget(context)
  let alert = switch (target.relation, target.name) {
  | (Self, _) => authoredAlert("stackKnockbackSelf", ~options=info)
  | (_, Some(name)) =>
    authoredAlert("stackKnockbackPlayer", ~options={...info, values: dict{"target": name}})
  | _ => authoredAlert("stackKnockback", ~options=info)
  }
  {alerts: [alert]}
}

let exitsEncounter = (state, world, id) =>
  state.stigmaActorId->Null.mapOr(true, actorId => world.actor(id).matches(actorId))

let stigmaExit = bindExit({
  id: "stigma-exit",
  eventGroup: "stigma-exit",
  events: {
    defeated: {
      match: {target: stigma},
      condition: ({event, state, world}: defeatedContext) =>
        exitsEncounter(state, world, event.targetId),
      updateState: initialState,
    },
    removed: {
      match: {name: stigma},
      condition: ({event, state, world}: removedContext) => exitsEncounter(state, world, event.id),
      updateState: initialState,
    },
  },
})

let mindhack = (effectId, message) =>
  bindEffect({
    id: message,
    eventKind: GainsEffect,
    match: {effectId: One(effectId)},
    condition: isTarget,
    alert: authoredAlert(message, ~options=info),
  })

let encounter = define({
  id: "ew-dungeon-the-stigma-dreamscape",
  zoneId: Zone("3DA"),
  initialState,
  triggers: [
    bindSystemLog({
      id: "arena-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: Many(["ECF", "ED0", "ED2"])},
      updateState: _ => initialState(),
    }),
    omegaCast("left-side-cannons", One("6320"), goLeft()),
    omegaCast("right-side-cannons", One("6321"), goRight()),
    omegaCast("forward-interceptors", One("6322"), getBehind()),
    omegaCast("rear-interceptors", One("6324"), callout("goInFrontOfBoss", ~options=info)),
    bindMarker({
      id: "chemical-missile",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      condition: isTarget,
      response: spread(),
    }),
    bindMarker({
      id: "electric-slide",
      eventKind: HeadMarker,
      match: {markerId: One("0121")},
      postRun: electricSlide,
    }),
    bindTether({
      id: "guided-missile",
      eventKind: Tether,
      match: {id: One("0011")},
      condition: isTarget,
      alert: authoredAlert("guidedMissileSelf"),
    }),
    omegaCast("mustard-bomb", One("632B"), tankBuster({})),
    lambdaCast("assault-cannon", One("63AB"), callout("lastDashWall")),
    bindMarker({
      id: "sniper-cannon",
      eventKind: HeadMarker,
      match: {markerId: Many(sniperMarkers.keys)},
      condition: ({event, world}: sniperContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      postRun: ({event}: sniperContext) =>
        switch sniperMarkers.get(event.markerId) {
        | None => {diagnostic: InsufficientEvidence}
        | Some(num) => {
            alerts: [withValues(authoredAlert("sniperCannonSelf"), dict{"num": Numeric(num)})],
          }
        },
    }),
    lambdaCast("wheel", One("63B5"), tankBuster({})),
    lambdaCast("atomic-flame", One("63B4"), aoe()),
    bindAbility({
      // Other dragons also appear outside this arena. Only Stigma-4's casts confirm engagement.
      id: "stigma-engaged",
      eventKind: ActionEffect,
      match: {abilityId: Many(["6435", "6429", "6C4B"]), source: stigma},
      updateState: ({event}: engageContext) => {stigmaActorId: Null.make(event.sourceId)},
    }),
    stigmaExit,
    bindCombatantName({
      id: "touchdown",
      eventKind: AddedCombatant,
      match: {name: "Hybrid Dragon"},
      condition: ({state}: spawnContext) => state.stigmaActorId->Null.toOption->Option.isSome,
      postRun: ({event}: spawnContext) => {
        let message = switch event.x {
        | Measured(x) if x > 0.0 => "global.direction.E"
        | Measured(x) if x < 0.0 => "global.direction.W"
        | _ => "avoidDragonBreath"
        }
        {alerts: [authoredAlert(message, ~options=info)]}
      },
    }),
    bindAbility({
      id: "rush",
      eventKind: StartsUsing,
      match: {abilityId: One("642D"), source: "Proto-rocket Punch"},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("avoidSideDashes"),
    }),
    bindAbility({
      id: "electromagnetic-release",
      eventKind: StartsUsing,
      match: {abilityId: Many(["6434", "6432"]), source: stigma},
      delayMs: Computed(
        ({event}: castContext) => ReactionTiming.remaining(event.castTimeMs, 4000.0),
      ),
      task: {cancelOn: {triggerId: Many(["arena-seal", "stigma-exit"])}},
      postRun: ({event}: castContext) => {
        let message = event.abilityId == "6434" ? "global.getOut" : "global.getIn"
        {alerts: [authoredAlert(message)]}
      },
    }),
    frameCast("left-proto-wave-cannon", One("642A"), goLeft()),
    frameCast("right-proto-wave-cannon", One("642B"), goRight()),
    mindhack(forcedMarch.forward, "mindhackForward"),
    mindhack(forcedMarch.backward, "mindhackBack"),
    mindhack(forcedMarch.left, "mindhackLeft"),
    mindhack(forcedMarch.right, "mindhackRight"),
    stigmaCast("atomic-ray", One("6436"), callout("global.bleedAoe", ~options=info)),
  ],
})
