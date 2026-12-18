open EncounterDefinition
module Evidence = PositionEvidence
module Compass = CompassGeometry

type state = RokkonVariantState.state
type sourceEvent = {sourceId: string}
type thrallContext = {
  state: state,
  event: sourceEvent,
  world: Evidence.world,
  query: option<Evidence.outcome>,
}
let cast = castFrom("Shishio")
let swipe: castMatch = {abilityId: Many(["83F0", "83F1"]), source: "Devilish Thrall"}
let thrallCenter: Compass.point = {x: -40.0, y: -300.0}
let rules = [
  cast("enkyo", One("83F5"), aoe()),
  cast("splitting-cry", One("83F6"), tankBuster({})),
  cast("noble-pursuit", One("83E6"), callout("betweenRingsOutsideLine")),
  cast("thunder-vortex", One("83F4"), callout("global.getUnder", ~options={severity: Info})),
  bindAbility({
    id: "devilish-thrall-collect",
    eventKind: StartsUsing,
    match: swipe,
    updateState: ({state, event, world}: thrallContext) =>
      switch world.actor(Some(event.sourceId)).reference->Null.toOption {
      | Some(actor)
        if !(
          state.thralls->Array.some(thrall =>
            thrall->Null.mapOr(false, actorRef => actorRef.id == actor.id)
          )
        ) => {
          ...state,
          thralls: state.thralls->Array.concat([Null.make(actor)]),
        }
      | _ => state
      },
  }),
  bindPositionCast({
    id: "devilish-thrall-safe-spot",
    eventKind: StartsUsing,
    match: swipe,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    request: ({state, world}: thrallContext) =>
      RokkonThrallPosition.requestThrallPositions(world, state.thralls),
    postRun: ({state, world, query}: thrallContext) => {
      let next = {...state, thralls: []}
      switch RokkonThrallPosition.safeThrallDirection(thrallCenter, world, state.thralls, query) {
      | None => {state: next, diagnostic: InsufficientEvidence}
      | Some(safe) => {state: next, alerts: [authoredAlert("global.direction." ++ safe)]}
      }
    },
  }),
]
