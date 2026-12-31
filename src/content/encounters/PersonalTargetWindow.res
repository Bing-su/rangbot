open EncounterDefinition

type source = Markers(markerMatch) | Hits(castMatch) | Casts(castMatch)
type startTime = FirstRow | PreviousCall
type assignment = | @as("marked") Marked | @as("waiting") Waiting
type window = {assignment?: assignment}
type input = {...targetContext, localState: window}
type start<'state> = {state: 'state}
type result = {localState: window, alerts: array<authoredAlert>}
type handler<'match, 'state> = {
  match: 'match,
  condition?: input => bool,
  collect?: input => window,
  preRun?: input => window,
  updateState?: start<'state> => 'state,
  delayMs?: float,
  suppressMs?: float,
  postRun?: input => result,
}
let observe = (id, source, ~collectMs, ~suppressMs, ~onStart=?, ~since=FirstRow, decide) => {
  // Membership is known at receipt. A player identified later cannot claim an earlier marker.
  let personal = (ctx: input) => isTarget((ctx :> targetContext))
  let handlers = match => [
    {
      match,
      condition: ctx =>
        (since == PreviousCall || ctx.localState.assignment == Some(Waiting)) && personal(ctx),
      collect: _ => {assignment: Marked},
    },
    {
      match,
      delayMs: collectMs,
      suppressMs,
      // Some casts keep personal evidence even while the next call is suppressed.
      preRun: ctx =>
        switch since {
        | FirstRow => {assignment: personal(ctx) ? Marked : Waiting}
        | PreviousCall => ctx.localState
        },
      updateState: ?(onStart->Option.map(f => ({state}: start<_>) => f(state))),
      postRun: ({event, world, localState}) => {
        localState: {},
        alerts: decide(localState.assignment == Some(Marked), event, world),
      },
    },
  ]
  let bind = (kind, match) => {
    let events = Dict.make()
    events->Dict.set(kind, handlers(match))
    bindEventGroup({id, events})
  }
  switch source {
  | Markers(match) => bind("headMarker", match)
  | Casts(match) => bind("StartsUsing", match)
  | Hits(match) => bind("ActionEffect", match)
  }
}
