module F = LightHeavyweightFixture
module Input = CombatInputFixture

let raid = "r4n"
let boss = F.boss("Wicked Thunder")
let player = F.actor("10000001", "Player")
let cleave = (id, side) => {
  let parameter = side == "left" ? "11D8" : "11D6"
  `273 111:${id}:0197:${parameter}:0:0:0`
}
let position = (id, heading) => `271 10F:${id}:${Float.toString(heading)}:00:00:100:100:0`
let witch = (x, y) =>
  "263 107:40000010:92B5:" ++ Float.toString(x) ++ ":" ++ Float.toString(y) ++ ":0:0"
let openingInputs = events =>
  [
    F.zone(1.0, "4CF"),
    F.player(2.0, 0.0, player.id, player.name),
    F.log(3.0, 0.0, "260 104:1:0:1:1"),
    F.log(4.0, 0.0, "260 104:1:1:1:1"),
  ]->Array.concat(F.scheduled(5, events))
let run = events => F.withInputs(raid, openingInputs(events), ())
let driver = sourceId => {
  let run = F.driver(raid, sourceId, None, None)
  F.snapshot(run, "4CF")
  run
}
let cast = id => Input.cast(id, boss, None, None)
let action = id => Input.action(id, boss, None)
let sample = (id, atMs, heading): PositionQueryFields.sample => {
  actorId: id,
  sampledAtMs: atMs,
  x: 100.0,
  y: 100.0,
  ?heading,
}
let positionReply = positions => PositionQuery.Positions({positions: positions})
