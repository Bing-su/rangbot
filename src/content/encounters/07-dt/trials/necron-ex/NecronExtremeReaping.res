open EncounterDefinition
module Data = NecronExtremeState
module Evidence = PositionEvidence
module Positions = PositionQueryFields

type state = Data.state
type cropEffect = {targetId: string, count: string}
type captured = {actors: array<Evidence.reference>}
type cropContext = {
  state: state,
  event: cropEffect,
  world: Evidence.world,
  nowMs: float,
  capture: captured,
  query: option<Positions.outcome>,
}
type marker = {markerId: string}
type markerContext = {state: state, event: marker}

let info = {severity: Info}
let reapingDirection = matchMarkers([
  ("025C", "out"),
  ("025D", "in"),
  ("025E", "middle"),
  ("025F", "sides"),
])
let cropCounts = ["3B8", "3B9", "3BA", "3BB"]
let cropMatch: countedEffectMatch = {effectId: One("808"), count: Many(cropCounts)}

let cropReferences = (actors: dict<Evidence.reference>) => {
  let actors = cropCounts->Array.filterMap(count => actors->Dict.get(count))
  let unique = actors->Array.map(actor => actor.id)->Set.fromArray
  if actors->Array.length == 4 && unique->Set.size == 4 {
    actors
  } else {
    []
  }
}

let hasFourCrops = ({state}: cropContext) => cropReferences(state.cropActors)->Array.length == 4
let captureCrops = ({state}: cropContext): captured => {actors: cropReferences(state.cropActors)}
let requestCrops = ({capture, nowMs}: cropContext) => Some(
  Positions.actors({
    actorIds: capture.actors->Array.map(actor => actor.id),
    notBeforeMs: nowMs,
    maxAgeMs: 1000.0,
    timeoutMs: 1000.0,
  }),
)

let resolveCropOrder = ({state, capture, query, world}: cropContext): decision<state> =>
  switch query->Positions.positions {
  | Some(positions) if state.reapingDirections->Array.length == 4 =>
    let heights = capture.actors->Array.map(actor => {
      if world.actor(Some(actor.id)).matchesReference(Null.make(actor)) {
        positions
        ->Array.find(sample => sample.actorId == actor.id)
        ->Option.flatMap(sample => sample.z)
      } else {
        None
      }
    })
    let low = heights->Array.filterMap(z => z->Option.filter(z => z < 5.0))
    if heights->Array.includes(None) || low->Array.length != 1 {
      {diagnostic: InsufficientEvidence}
    } else {
      let offset = heights->Array.indexOf(low->Array.get(0))
      let twice = state.reapingDirections->Array.concat(state.reapingDirections)
      {state: {...state, cropOrder: twice->Array.slice(~start=offset, ~end=offset + 4)}}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }

let countReaping = ({state}: Data.context) => {...state, reapingCasts: state.reapingCasts + 1}

let recordDirection = ({state, event}: markerContext): decision<state> =>
  switch reapingDirection.get(event.markerId) {
  | None => {}
  | Some(direction) =>
    let reapingDirections = state.reapingDirections->Array.concat([direction])
    let first = reapingDirections->Array.get(0)->Option.getOr(direction)
    let next = {...state, reapingDirections}
    let alerts = switch state.reapingCasts {
    | 1 => [authoredAlert("reaping." ++ first, ~options=info)]
    | 2 => [authoredAlert("reapingStored", ~options={...info, values: dict{"direction": first}})]
    | _ => []
    }
    alerts->Array.length == 0 ? {state: next} : {state: next, alerts}
  }

let blight = ({state, event}: Data.castContext): decision<state> => {
  let direction = state.reapingDirections->Array.get(0)->Option.getOr("unknown")
  let stack = event.abilityId == "AE0D" ? "healers" : "partners"
  {
    state: {...state, reapingDirections: []},
    alerts: [
      authoredAlert(
        "reapingBlight",
        ~options={...info, values: dict{"direction": direction, "stack": stack}},
      ),
    ],
  }
}

let recordCropActor = ({state, event, world}: cropContext) => {
  switch world.actor(Some(event.targetId)).reference->Null.toOption {
  | None => state
  | Some(actor) =>
    let cropActors = Dict.copy(state.cropActors)
    cropActors->Dict.set(event.count, actor)
    {...state, cropActors}
  }
}

let announceSeasons = ({state, event}: Data.castContext): decision<state> => {
  let next = {...state, cropActors: Dict.make(), cropOrder: [], reapingDirections: []}
  switch state.cropOrder->Array.slice(~end=4) {
  | [first, second, third, fourth] =>
    let stack = event.abilityId == "B06F" ? "healers" : "partners"
    {
      state: next,
      alerts: [
        authoredAlert(
          "cropOrder",
          ~options={
            ...info,
            durationMs: 18000.0,
            values: dict{
              "first": first,
              "second": second,
              "third": third,
              "fourth": fourth,
              "stack": stack,
            },
          },
        ),
      ],
    }
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let rules = [
  bindAbility({
    id: "soul-reaping-cast",
    eventKind: StartsUsing,
    match: {abilityId: Many(["AE0C", "AE14"])},
    updateState: countReaping,
  }),
  bindMarker({
    id: "soul-reaping-marker",
    eventKind: HeadMarker,
    match: {markerId: Many(["025C", "025D", "025E", "025F"])},
    postRun: recordDirection,
  }),
  bindAbility({
    id: "twofold-fourfold-blight",
    eventKind: StartsUsing,
    match: {abilityId: Many(["AE0D", "AE0E"])},
    postRun: blight,
  }),
  bindCountedEffect({
    id: "crop-actors",
    eventKind: GainsEffect,
    match: cropMatch,
    updateState: recordCropActor,
  }),
  bindCountedPosition({
    id: "crop-order",
    eventKind: GainsEffect,
    match: cropMatch,
    condition: hasFourCrops,
    capture: captureCrops,
    suppressMs: Fixed(60000.0),
    request: requestCrops,
    postRun: resolveCropOrder,
  }),
  bindAbility({
    id: "second-fourth-season",
    eventKind: StartsUsing,
    match: {abilityId: Many(["B06F", "B070"])},
    postRun: announceSeasons,
  }),
]
