open EncounterDefinition
module Data = EnuoExtremeState
module Geometry = EnuoGeometry
module Position = ActorPositionEvidence

type tether = {sourceId: string}
type orbContext = {state: Data.state, event: tether, world: Data.world, context: Data.configured}

let info = {severity: Info}
let portalDirection = (value: Geometry.portal) => (value :> Geometry.direction)

let orbAlert = (start, darkOrbs, strategy) => {
  if strategy == "tank" {
    Some(
      authoredAlert(
        "tankOrbs",
        ~options={...info, values: dict{"direction": Geometry.rotate16(start, 1.0)}},
      ),
    )
  } else {
    let order = Array.fromInitializer(~length=8, index =>
      Geometry.rotate8(start, Int.toFloat(index))
    )
    let index = Data.strategyNumber(strategy) -. 1.0
    if index >= 0.0 && index < 8.0 {
      let index = Float.toInt(index)
      let light = order->Array.filter(orb => !(darkOrbs->Array.includes(orb)))->Array.get(index)
      let dark = order->Array.filter(orb => darkOrbs->Array.includes(orb))->Array.get(index)
      switch (light, dark) {
      | (Some(light), Some(dark)) =>
        Some(
          authoredAlert("orbSoaks", ~options={...info, values: dict{"light": light, "dark": dark}}),
        )
      | _ => None
      }
    } else {
      None
    }
  }
}

let trackRotation = ({state, event}: Data.castContext) => {
  ...state,
  rotation: event.abilityId == "C353" ? Geometry.Clockwise : Geometry.Counterclockwise,
}

let recordCone = ({state, event}: Data.extraContext) => {
  ...state,
  gazeCone: Null.make(event.heading->CompassGeometry.headingBearingRadians->Geometry.direction8),
  darkOrbs: [],
}

let warnPath = ({state, event}: Data.extraContext): decision<Data.state> => {
  let {first, last} = Geometry.gazePath(event.heading, state.rotation)
  {
    alerts: [
      authoredAlert(
        "gazePath",
        ~options={
          ...info,
          durationMs: 11300.0,
          values: dict{
            "first": first,
            "last": last,
            "rotation": Geometry.rotationKey(state.rotation),
          },
        },
      ),
    ],
  }
}

let collectingOrbs = ({state}: orbContext) =>
  state.gazeCone != Null.null && state.darkOrbs->Array.length < 4

let trackOrb = ({state, event, world, context}: orbContext): decision<Data.state> => {
  switch (
    Position.available(world.actorPosition, event.sourceId, 30000.0),
    state.gazeCone->Null.toOption,
  ) {
  | (Some(position), Some(cone)) =>
    let portal = Geometry.portalDirection({x: position.x, y: position.y})
    let direction = portalDirection(portal)
    if portal == Middle || state.darkOrbs->Array.includes(direction) {
      {}
    } else {
      let darkOrbs = state.darkOrbs->Array.concat([direction])
      let next = {...state, darkOrbs}
      if darkOrbs->Array.length < 4 {
        {state: next}
      } else {
        let start = state.rotation == Clockwise ? cone : Geometry.rotate8(cone, -1.0)
        switch orbAlert(start, darkOrbs, context.options.gazeOrbStrat) {
        | None => {state: next, diagnostic: InsufficientEvidence}
        | Some(alert) => {state: next, alerts: [alert]}
        }
      }
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let rules = [
  bindAbility({
    id: "gaze-rotation",
    eventKind: StartsUsing,
    match: {abilityId: Many(["C353", "C354"]), source: "Enuo"},
    updateState: trackRotation,
  }),
  bindCastExtra({
    id: "gaze-path",
    eventKind: StartsUsingExtra,
    match: {id: One("C355")},
    suppressMs: Fixed(30000.0),
    delayMs: Fixed(200.0),
    updateState: recordCone,
    postRun: warnPath,
  }),
  bindTether({
    id: "gaze-orbs",
    eventKind: Tether,
    match: {id: One("0196")},
    condition: collectingOrbs,
    postRun: trackOrb,
  }),
]
