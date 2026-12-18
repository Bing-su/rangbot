open EncounterDefinition
module Fight = SouthHornState
module Position = SouthTabletPositions
module Compass = CompassGeometry
module Query = PositionQueryFields

type captured = {rotation: Null.t<float>}
type context = Fight.captured<captured>
let ageMs = 750.0
type pose = {playerId: option<string>, y: option<float>, heading: option<float>}
let observed = ({event, world}: context) => {
  let playerId = world.player.id
  let y =
    playerId
    ->Option.flatMap(id => ActorPositionEvidence.available(world.actorPosition, id, ageMs))
    ->Option.map(point => point.y)
  let heading = switch event.heading {
  | Compass.Measured(heading) => Some(heading)
  | _ =>
    ActorPositionEvidence.available(
      world.actorPosition,
      event.sourceId,
      ageMs,
    )->Option.flatMap(point => point.heading)
  }
  {playerId, y, heading}
}

type rotationCalls = {turn: string, early: string, behind: string, around: string}
let left = {
  turn: "global.goLeft",
  early: "leftThenBehind",
  behind: "leftBehind",
  around: "rightAround",
}
let right = {
  turn: "global.goRight",
  early: "rightThenBehind",
  behind: "rightBehind",
  around: "leftAround",
}

let facing = (heading): option<Fight.platform> =>
  switch Float.toInt(
    Math.round(Compass.headingBearingRadians(heading) /. (Math.Constants.pi /. 2.0)),
  ) {
  | 0 | 4 => Some(N)
  | 2 => Some(S)
  | _ => None
  }

let front = (y, heading) =>
  switch (y->Option.flatMap(Position.platform), heading->Option.flatMap(facing)) {
  | (Some(player), Some(boss)) => player == boss
  | _ => false
  }
let even = number => Float.mod(number, 2.0) == 0.0

let tabletRotation = bindPositionCast({
  id: "tablet-rotation",
  eventKind: StartsUsing,
  match: {source: Position.tablet, abilityId: Many(["A301", "A302"])},
  capture: ({state}: context) => {rotation: state.tablet.rotation},
  updateState: ({state}: context) => {
    let rotation =
      state.tablet.rotation->Null.toOption->Option.map(number => number +. 1.0)->Null.fromOption
    {...state, tablet: {...state.tablet, rotation}}
  },
  task: {key: _ => "rotation", policy: ReplacePending},
  request: (input: context) =>
    switch input.capture.rotation->Null.toOption {
    | Some(rotation) if !even(rotation) =>
      let {playerId, y, heading} = observed(input)
      switch playerId {
      | Some(id) if Option.isNone(y) || Option.isNone(heading) =>
        let actorIds = Option.isNone(heading) ? [id, input.event.sourceId] : [id]
        Some(Query.actors({actorIds, maxAgeMs: ageMs, timeoutMs: ageMs}))
      | _ => None
      }
    | _ => None
    },
  postRun: (input: context): decision<Fight.state> => {
    let {capture, context, event, state, query, world} = input
    let calls = event.abilityId == "A301" ? left : right
    let optimized = context.options.demonTabletRotation == "optimization"
    switch capture.rotation->Null.toOption {
    | None => {alerts: [authoredAlert(calls.turn)]}
    | Some(rotation) if even(rotation) => {
        alerts: [
          authoredAlert(state.tablet.frontAtRotation && optimized ? calls.around : calls.behind),
        ],
      }
    | Some(_) =>
      let observed = observed(input)
      let positions = query->Query.positions->Option.getOr([])
      let y =
        positions
        ->Array.find(sample => world.player.matches(sample.actorId))
        ->Option.map(sample => sample.y)
        ->Option.orElse(observed.y)
      let boss = world.actor(Some(event.sourceId))
      let heading = observed.heading->Option.orElse(
        positions
        ->Array.find(sample => boss.matches(sample.actorId))
        ->Option.flatMap(sample => sample.heading),
      )
      let frontAtRotation = front(y, heading)
      {
        state: {...state, tablet: {...state.tablet, frontAtRotation}},
        alerts: [authoredAlert(frontAtRotation && !optimized ? calls.early : calls.turn)],
      }
    }
  },
})
