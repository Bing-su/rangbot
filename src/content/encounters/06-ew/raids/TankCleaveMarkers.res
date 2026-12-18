open EncounterDefinition

type batch = {startedAt: float, onSelf: bool}
type timing = {collectMs: float, suppressMs: float}
type state = {tankCleave: Null.t<batch>}
type markerContext = {state: state, event: targetEvent, world: targetWorld, nowMs: float}
type warningContext = {state: state}

let cleaveTiming = {collectMs: 300.0, suppressMs: 5000.0}
let initialState = () => {tankCleave: Null.null}

let collect = (previous, nowMs, onSelf, timing: timing) =>
  switch previous->Null.toOption {
  | Some(batch) if nowMs -. batch.startedAt < timing.suppressMs =>
    if onSelf && !batch.onSelf && nowMs -. batch.startedAt <= timing.collectMs {
      {...batch, onSelf}
    } else {
      batch
    }
  | _ => {startedAt: nowMs, onSelf}
  }

let update = ({state, event, world, nowMs}: markerContext) => {
  tankCleave: Null.make(collect(state.tankCleave, nowMs, isTarget({event, world}), cleaveTiming)),
}

let warning = ({state}: warningContext): decision<state> => {
  let onSelf = state.tankCleave->Null.mapOr(false, batch => batch.onSelf)
  {alerts: [authoredAlert(onSelf ? "global.tankCleave" : "global.avoidTankCleave")]}
}

let rules = (id, markerId) => {
  let match = {markerId: One(markerId)}
  [
    bindMarker({id: id ++ "-collect", eventKind: HeadMarker, match, updateState: update}),
    bindMarker({
      id: id ++ "-warning",
      eventKind: HeadMarker,
      match,
      delayMs: Fixed(cleaveTiming.collectMs),
      suppressMs: Fixed(cleaveTiming.suppressMs),
      postRun: warning,
    }),
  ]
}
