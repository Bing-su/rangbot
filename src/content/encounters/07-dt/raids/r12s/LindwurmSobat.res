open EncounterDefinition
module Fight = LindwurmState
module Geometry = LindwurmGeometry
module Rules = LindwurmRules
type context = Fight.context
type state = Fight.state
let turns = dict{"B521": 0.0, "B522": -4.0, "B523": -8.0, "B524": -12.0}

let behindAlert = direction => {
  let key = Option.isNone(direction) ? "global.getBehind" : "getBehindDirection"
  authoredAlert(key, ~options={values: dict{"direction": direction->Option.getOr("unknown")}})
}

// Facing determines the safe side here. Tether direction uses the arena center.
let actorBehind = (world: Fight.world, id) =>
  id
  ->Option.flatMap(id => ActorPositionEvidence.available(world.actorPosition, id, 1000.0))
  ->Option.flatMap(position => position.heading)
  ->Option.map(heading =>
    Geometry.rotate16(Geometry.heading16(CompassGeometry.headingBearingRadians(heading)), 8.0)
  )
  ->behindAlert

let doubleSobatTurn_postRun = ({event}: context): decision<state> => {
  let source = event.sourceSnapshot
  let target = event.targetSnapshot
  switch (
    Fight.point(source.x, source.y),
    Fight.point(target.x, target.y),
    turns->Dict.get(event.abilityId),
  ) {
  | (Some(source), Some(target), Some(turn)) =>
    let direction =
      CompassGeometry.bearingRadians(source, target)->Option.map(bearing =>
        Geometry.rotate16(Geometry.heading16(bearing), turn +. 8.0)
      )
    {alerts: [behindAlert(direction)]}
  | _ => Rules.alert("global.getBehind")
  }
}
let snakingKick =
  R12sSobat.snakingKick((world, id) => actorBehind(world, Some(id)))->Fight.raidTrigger
let grotesquerieTurn_postRun = ({state, world}: context): decision<state> => {
  alerts: [actorBehind(world, state.replication2.bossId->Null.toOption)],
}
let finisherAlert = (key, options: RaidTrigger.calloutOptions) => {
  let severity: severity = switch options.severity {
  | Info => Info
  | Alert => Alert
  | Alarm => Alarm
  }
  authoredAlert(key, ~options={severity: severity})
}
let esotericFinisher =
  R12sSobat.esotericFinisher(
    (world: Fight.world) => world.player.role(),
    finisherAlert,
  )->Fight.raidTrigger

let rules = [
  bindMarker({
    id: "double-sobat-shared",
    eventKind: HeadMarker,
    match: {markerId: One("0256")},
    response: sharedTankBuster(),
  }),
  bindAbility({
    id: "double-sobat-turn",
    eventKind: ActionEffect,
    match: {abilityId: Many(["B521", "B522", "B523", "B524"]), source: "Lindwurm"},
    suppressMs: Fixed(1000.0),
    postRun: doubleSobatTurn_postRun,
  }),
  snakingKick,
  bindAbility({
    id: "grotesquerie-turn",
    eventKind: ActionEffect,
    match: {abilityId: One("B4EA"), source: "Lindwurm"},
    suppressMs: Fixed(9999000.0),
    postRun: grotesquerieTurn_postRun,
  }),
  esotericFinisher,
]
