open EncounterDefinition
open! MadState
module Rules = MadRules
open MadPhase

let towerByNpc: dict<towerKind> = dict{
  "1EBFBB": Blue,
  "1EBFBC": Purple,
  "1EBFBD": Yellow,
  "1EBFBE": Eye,
  "1EBFBF": FakeEye,
}
let towerByOffset: array<towerKind> = [
  Blue,
  Blue,
  Purple,
  Yellow,
  Purple,
  Yellow,
  FakeEye,
  Eye,
  FakeEye,
  Eye,
]

let imageTowerEntities_condition = ({event} as context: context) =>
  inP1(context) && event.change != "Remove"
let imageTowerEntities_updateState = ({event, state, world}: context) => {
  let kind = MemoryFields.memoryNpcId(memory(event))->Option.flatMap(id => towerByNpc->Dict.get(id))
  switch (kind, world.actor(Some(event.id)).id) {
  | (Some(kind), Some(id)) if state.towers.actors->Dict.get(id) != Some(kind) => {
      ...state,
      towers: {...state.towers, actors: Input.collect(state.towers.actors, id, kind)},
    }
  | _ => state
  }
}
let imageTowerPulseReference_updateState = ({state, nowMs}: context) => {
  ...state,
  towers: {...state.towers, pulseAtMs: Null.make(nowMs)},
}
let imageTowerWaveCannonResolved_condition = ({state} as context: context) =>
  inP1(context) && !state.towers.cannonWarningDone
let imageTowerWaveCannonResolved_updateState = ({state}: context) => {
  ...state,
  towers: {...state.towers, cannonWarningDone: true},
}
let imageTowerAnimation_postRun = ({event, state, world, nowMs}: context): option<Rules.decision> =>
  switch world.actor(Some(event.id)).id {
  | None => None
  | Some(id) =>
    let {actors, highestId, pulseAtMs, cannonWarningDone} = state.towers
    let actorNumber = Float.parseInt(id, ~radix=16)
    let knownKind = actors->Dict.get(id)
    // Infer actor order only during the early Wave Cannon window. BNpcID takes priority.
    let inferOrder =
      highestId->Null.toOption->Option.isNone &&
      pulseAtMs->Null.toOption->Option.mapOr(false, pulse => nowMs -. pulse < 7400.0) &&
      (knownKind->Option.isNone || knownKind == Some(Blue))
    if !cannonWarningDone && (knownKind == Some(Blue) || inferOrder) {
      Some({
        state: {
          ...state,
          towers: {
            ...state.towers,
            highestId: inferOrder ? Null.make(actorNumber) : highestId,
            cannonWarningDone: true,
          },
        },
        alerts: [authoredAlert("waveCannonSpread")],
      })
    } else {
      let offsetKind =
        highestId
        ->Null.toOption
        ->Option.flatMap(highest => {
          let index = highest -. actorNumber
          index >= 0.0 && index < Int.toFloat(towerByOffset->Array.length)
            ? towerByOffset->Array.get(Float.toInt(index))
            : None
        })
      switch knownKind->Option.orElse(offsetKind) {
      | Some(Purple) => Some(Rules.alert("imageTowerEast"))
      | Some(Yellow) => Some(Rules.alert("imageTowerWest"))
      | Some((Eye | FakeEye) as kind) =>
        let gaze = kind == Eye ? Away : Towards
        let key = "imageGazeLater." ++ gazeKey(gaze)
        Some({
          state: {...state, towers: {...state.towers, gaze: Null.make(gaze)}},
          alerts: [authoredAlert(key, ~options={...info, durationMs: 4700.0})],
        })
      | _ => None
      }
    }
  }

let imageTowerAnimation = bindExtraControlDecision({
  id: "image-tower-animation",
  eventKind: ActorControlExtra,
  match: {category: One("019D"), param1: One("40"), param2: One("80")},
  condition: inP1,
  postRun: imageTowerAnimation_postRun,
})

let rules = [
  bindMemoryObserver({
    id: "image-tower-entities",
    eventKind: CombatantMemory,
    condition: imageTowerEntities_condition,
    updateState: imageTowerEntities_updateState,
  }),
  bindExecution({
    id: "image-tower-pulse-reference",
    eventKind: ActionExecution,
    match: {source: image, abilityId: One("BAA9")},
    condition: inP1,
    suppressMs: Fixed(1000.0),
    updateState: imageTowerPulseReference_updateState,
  }),
  bindExecution({
    id: "image-tower-wave-cannon-resolved",
    eventKind: ActionExecution,
    match: {source: image, abilityId: One("BAA8")},
    condition: imageTowerWaveCannonResolved_condition,
    updateState: imageTowerWaveCannonResolved_updateState,
  }),
  imageTowerAnimation,
]
