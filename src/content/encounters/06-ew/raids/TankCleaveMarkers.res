open EncounterDefinition
module Window = PersonalTargetWindow

type state = {tankCleave: Null.t<Window.window>}
type markerContext = {state: state, event: targetEvent, world: targetWorld, nowMs: float}
type warningContext = {state: state}
let initialState = () => {tankCleave: Null.null}

let paired = (id, markerId, ~warningId, ~timing: Window.timing, warn) => {
  let match = {markerId: One(markerId)}
  let updateState = ({state, event, world, nowMs}: markerContext) => {
    let onSelf = isTarget({event, world})
    {tankCleave: Null.make(Window.collect(state.tankCleave, nowMs, onSelf, timing))}
  }
  [
    bindMarker({id: id ++ "-collect", eventKind: HeadMarker, match, updateState}),
    bindMarker({
      id: warningId,
      eventKind: HeadMarker,
      match,
      delayMs: Fixed(timing.collectMs),
      suppressMs: Fixed(timing.suppressMs),
      postRun: ({state}: warningContext) =>
        warn(state.tankCleave->Null.mapOr(false, batch => batch.onSelf)),
    }),
  ]
}

let rules = (id, markerId) =>
  paired(
    id,
    markerId,
    ~warningId=id ++ "-warning",
    ~timing={collectMs: 300.0, suppressMs: 5000.0},
    onSelf => announce(onSelf ? "global.tankCleave" : "global.avoidTankCleave"),
  )
