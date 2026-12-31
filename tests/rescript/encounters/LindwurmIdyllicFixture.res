open EncounterTimelineScenario

let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let positions = [
  (100.0, 80.0),
  (120.0, 80.0),
  (120.0, 100.0),
  (120.0, 120.0),
  (100.0, 120.0),
  (80.0, 120.0),
  (80.0, 100.0),
  (80.0, 80.0),
]
let slot = (index): R12sReplicationModel.cloneAssignment => {
  direction: CompassGeometry.directions8->Array.get(Int.fromFloat(index))->Option.getOr("N"),
  cloneId: hex(1073741840.0 +. index)->String.toUpperCase,
  playerId: hex(268435457.0 +. index)->String.toUpperCase,
}
let tether = (id, index, source) => {
  let {cloneId, playerId} = slot(Int.toFloat(index))
  `Tether 23:${cloneId}:${source}:${playerId}:Player:0000:0000:${id}:0000:0000:0000`
}
let inputs = (~cloneName="Understudy", ~lockName="Lindschrat", ~stackSlots=[0, 2, 4, 6], ()) => {
  let lines = []
  positions->Array.forEachWithIndex(((x, y), index) => {
    let {cloneId} = slot(Int.toFloat(index))
    lines->Array.push(`271 10F:${cloneId}:0:00:00:${Driver.text(x)}:${Driver.text(y)}:0`)->ignore
    lines->Array.push(`273 111:${cloneId}:0197:11D2:0:0:0`)->ignore
    lines->Array.push(tether("0175", index, cloneName))->ignore
  })
  positions->Array.forEachWithIndex((_, index) =>
    lines
    ->Array.push(tether(stackSlots->Array.includes(index) ? "0171" : "0170", index, lockName))
    ->ignore
  )
  positions->Array.forEachWithIndex((_, index) =>
    lines->Array.push(tether("0175", index, lockName))->ignore
  )
  [
    Driver.wire(Input.zone(1.0, 0.0, "52F")),
    Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
    Driver.wire(Input.log(3.0, 2400.0, Input.cast("B509", boss, None, None))),
  ]->Array.concat(
    lines->Array.mapWithIndex((line, ordinal) => {
      let index = Int.toFloat(ordinal)
      Driver.wire(Input.log(index +. 4.0, 3000.0 +. index *. 150.0, line))
    }),
  )
}
