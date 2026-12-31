open EncounterDefinition
module Compass = CompassGeometry
module Position = ActorPositionEvidence
type state = DoomtrainState.state
type motionContext = {state: state, event: DoomtrainHail.move}
type castPosition = {x: option<Compass.logCoordinate>}
type castContext = {event: castPosition}
type player = {matchesOptional: option<string> => bool}
type world = {player: player, actorPosition: Position.read}
type marker = {data0?: string}
type trainContext = {state: state, nowMs: float, event: marker, world: world}

let castWindow: calloutOptions = {severity: Info, durationMs: 6700.0}
let cast = (id, abilityId, key) =>
  onCast(id, {abilityId: One(abilityId)}, callout(key, ~options=castWindow))

let trainCleave = ({state, world, nowMs}: trainContext): decision<state> => {
  let direction =
    state.addTrainId
    ->Null.toOption
    ->Option.flatMap(id => Position.observed(world.actorPosition, id, 30000.0))
    ->Option.flatMap((observation: Position.observation) =>
      // This speed and the marker-to-hit angle are specific to the normal train.
      DoomtrainGeometry.trainCleaveDirection(
        {x: observation.event.x, y: observation.event.y},
        nowMs -. observation.elapsedMs,
        {angle: 2.022, radiansPerMs: 0.000367},
      )
    )
  switch direction {
  | None => {diagnostic: InsufficientEvidence}
  | Some(direction) => {
      alerts: [
        authoredAlert(
          "addTrainCleave",
          ~options={values: dict{"direction": direction}, durationMs: 7600.0, countdownMs: 7600.0},
        ),
      ],
    }
  }
}

let encounter = define({
  id: "dt-trial-doomtrain",
  zoneId: Zone("51B"),
  initialState: DoomtrainState.initialState,
  triggers: [
    cast("lightning-express", "B232", "avoidLasers"),
    cast("windpipe", "B239", "drawIn"),
    onHeadMarker("tank-cleave", One("0157"), tankCleave(), ~condition=isTarget),
    bindAbility({
      id: "turret-side",
      eventKind: StartsUsing,
      match: {abilityId: One("B23D")},
      suppressMs: Fixed(1000.0),
      postRun: ({event}: castContext) =>
        switch event.x->Compass.measured {
        | None => {diagnostic: InsufficientEvidence}
        | Some(x) =>
          let key = x < 100.0 ? "turretsWest" : "turretsEast"
          {alerts: [authoredAlert(key, ~options=info)]}
        },
    }),
    bindMotion({
      id: "add-train",
      eventKind: ActorMove,
      match: {moveType: One("0096")},
      suppressMs: Fixed(9999000.0),
      updateState: ({state, event}: motionContext) => {...state, addTrainId: Null.make(event.id)},
    }),
    bindMarker({
      id: "add-train-cleave",
      eventKind: HeadMarker,
      match: {markerId: One("0282")},
      condition: ({event, world}: trainContext) => world.player.matchesOptional(event.data0),
      postRun: trainCleave,
    }),
    onCast(
      "derailment-siege",
      {abilityId: One("B250")},
      callout("towersThenPlatform", ~options={severity: Info, durationMs: 19700.0}),
    ),
    cast("headlight", "B244", "down"),
    cast("thunderous-breath", "B242", "up"),
    onActionExecution("shockwave", {abilityId: One("B24E")}, aoe(), ~delayMs=2700.0),
    onCast("unlimited-express", {abilityId: One("B237")}, aoe(), ~delayMs=Fixed(2700.0)),
    onCast(
      "battering-arms",
      {abilityId: One("B9A9")},
      callout("threeTowers", ~options={severity: Info, durationMs: 9100.0}),
    ),
    ...DoomtrainHail.rules,
  ],
})
