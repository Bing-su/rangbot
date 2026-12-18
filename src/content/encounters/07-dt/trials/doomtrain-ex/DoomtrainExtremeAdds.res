open EncounterDefinition
module Data = DoomtrainExtremeState
module Geometry = DoomtrainGeometry
module Position = ActorPositionEvidence

type marker = {markerId: string}
type markerContext = {state: Data.state, event: marker, nowMs: float, world: Data.world}
type personalContext = {...targetContext, state: Data.state}

let travel = (speed: Data.speed): Geometry.motion =>
  switch speed {
  | Slow => {angle: 3.122, radiansPerMs: 0.0005666}
  | Fast => {angle: 4.1697, radiansPerMs: 0.00061112}
  }

let direction = ({state, world, nowMs}: markerContext): decision<Data.state> => {
  let observed =
    state.train
    ->Null.toOption
    ->Option.flatMap(train =>
      Position.observed(world.actorPosition, train.id, 30000.0)->Option.flatMap(observation =>
        Geometry.trainCleaveDirection(
          {x: observation.event.x, y: observation.event.y},
          nowMs -. observation.elapsedMs,
          travel(train.speed),
        )
      )
    )
  switch observed {
  | None => {diagnostic: InsufficientEvidence}
  | Some(direction) => {
      state: {...state, trainDirection: Null.make(direction)},
      alerts: [
        authoredAlert(
          "trainDirection",
          ~options={severity: Info, values: dict{"direction": direction}},
        ),
      ],
    }
  }
}

let rules = [
  bindMotion({
    id: "train-speed",
    eventKind: ActorMove,
    match: {moveType: Many(["0096", "00FA"])},
    condition: ({state, event, world}: Data.moveContext) =>
      state.trainDirection == Null.null &&
        state.train->Null.mapOr(true, train => world.actor(train.id).matches(event.id)),
    updateState: ({state, event}: Data.moveContext) => {
      let speed = event.moveType == "0096" ? Data.Slow : Data.Fast
      {...state, train: Null.make({Data.id: event.id, speed})}
    },
  }),
  bindMarker({
    id: "predict-train-cleave",
    eventKind: HeadMarker,
    match: {markerId: One("027F")},
    postRun: direction,
  }),
  bindMarker({
    id: "personal-add-cleave",
    eventKind: HeadMarker,
    match: {markerId: One("019C")},
    suppressMs: Fixed(1000.0),
    condition: ({event, world}: personalContext) => isTarget({event, world}),
    updateState: ({state}: personalContext) => {...state, cleaveOnMe: true},
  }),
  bindMarker({
    id: "add-assignment",
    eventKind: HeadMarker,
    match: {markerId: Many(["027D", "027E"])},
    postRun: ({state, event}: markerContext) => {
      let group = event.markerId == "027D" ? "healers" : "spread"
      let assignment = state.cleaveOnMe ? "cleave" : group
      {
        state: {...state, cleaveOnMe: false, trainDirection: Null.null},
        alerts: [
          authoredAlert(
            "trainAssignment",
            ~options={
              severity: Info,
              durationMs: 6500.0,
              values: dict{
                "direction": state.trainDirection->Null.toOption->Option.getOr("Unknown"),
                "assignment": assignment,
              },
            },
          ),
        ],
      }
    },
  }),
]
