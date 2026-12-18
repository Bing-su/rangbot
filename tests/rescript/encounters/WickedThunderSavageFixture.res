module F = LightHeavyweightFixture
module Input = CombatInputFixture
module Driver = EncounterDriver

type position = PositionQueryFields.sample
type date
@val @scope("Date") external utc: (int, int, int) => float = "UTC"
@new external jsDate: float => date = "Date"
@send external iso: date => string = "toISOString"
@send external hex: (int, @as(16) _) => string = "toString"

let raid = "r4s"
let boss = F.boss("Wicked Thunder")
let player = F.actor("10000001", "Player")
let inputs = events =>
  [F.zone(1.0, "4D0"), F.player(2.0, 0.0, player.id, player.name)]->Array.concat(
    F.scheduled(3, events),
  )
let report = (events, ~sourceId=?, ~context=?, ()) =>
  F.withInputs(raid, inputs(events), ~sourceId?, ~context?, ())
let cast = id => Input.cast(id, boss, None, None)
let action = id => Input.action(id, boss, None)
let position = (id, x, y) =>
  "271 10F:" ++ id ++ ":0:00:00:" ++ Float.toString(x) ++ ":" ++ Float.toString(y) ++ ":0"
let control = (id, parameter) => `273 111:${id}:0197:${parameter}:0:0:0`
let blank = value => value->Option.mapOr("", x => Float.toString(x))
let mine = (id, x, y, ~name="Electromine", ()) =>
  `AddCombatant 03:${id}:${name}:00:64:0000:00::0:0:100:100:0:0:0:0:${blank(x)}:${blank(y)}:0:0`
let hit = (ability, target, ~source=boss, ~multi=false, ()) => {
  let options: Input.aim = multi ? {target, targetIndex: 0.0, targetCount: 1.0} : {target: target}
  Input.action(ability, source, Some(options))
}
let mineHit = id => hit("95C7", F.actor(id, "Electromine"), ())

let twilight = (~positions=true, ()) => {
  let actors = positions
    ? [
        F.line(200.0, position("40000010", 100.0, 145.0)),
        F.line(200.0, position("40000011", 120.0, 165.0)),
        F.line(200.0, position("40000012", 100.0, 185.0)),
        F.line(200.0, position("40000013", 80.0, 165.0)),
      ]
    : []
  [F.line(100.0, cast("9623"))]
  ->Array.concat(actors)
  ->Array.concat([
    F.line(300.0, control("40000010", "11D8")),
    F.line(310.0, control("40000011", "11D8")),
    F.line(320.0, control("40000012", "11D9")),
    F.line(330.0, control("40000013", "11D9")),
    F.pause(430.0),
  ])
}
let mines = (~spark="95EC", ~star="2F0", ()) => [
  F.line(100.0, cast("95C5")),
  F.line(200.0, mine("40000010", Some(90.0), Some(90.0), ())),
  F.line(200.0, mine("40000011", Some(110.0), Some(90.0), ())),
  F.line(200.0, mine("40000012", Some(90.0), Some(110.0), ())),
  F.line(200.0, mine("40000013", Some(110.0), Some(110.0), ())),
  F.line(1000.0, mineHit("40000010")),
  F.line(1000.0, mineHit("40000011")),
  F.line(2500.0, mineHit("40000012")),
  F.line(2500.0, mineHit("40000013")),
  F.line(4000.0, mineHit("40000012")),
  F.line(4000.0, mineHit("40000013")),
  F.line(5000.0, cast(spark)),
  F.line(5100.0, Input.gain("B9A", boss, boss, Some(star), None)),
  F.pause(5200.0),
]

let swordId = index => hex(0x40000010 + index)->String.toUpperCase
let swordPositions: array<position> = Array.fromInitializer(~length=8, (index): position => {
  actorId: swordId(index),
  bnpcId: 17327.0,
  x: index < 4 ? 90.0 : 110.0,
  y: 190.0 -. Int.toFloat(mod(index, 4) * 15),
  sampledAtMs: 150.0,
})
let swordTower = x => {
  let fields = hit("9617", player, ())->String.split("|")
  fields->Array.setUnsafe(40, blank(x))
  fields->Array.join("|")
}
let swordActor = instance => instance == 0 ? boss.id : swordId(instance - 1)
let swordTether = (atMs, id, source, target) => {
  let time = jsDate(utc(2026, 10, 11) +. atMs)->iso
  `35|${time}|${swordActor(source)}|Sword|${swordActor(
      target,
    )}|Actor|0000|0000|${id}|0000|0000|0000|0`
}
let swordTethers = (~waves=4, ()) => {
  // Each triplet targets its predecessor. The safe swords progress 1–4 on the left and 4–1 on the right.
  let events = []
  let previous = ref([0, 0, 0])
  for wave in 0 to waves - 1 {
    for side in 0 to 1 {
      let safe = side == 0 ? 4 - wave : 5 + wave
      let sources =
        [1, 2, 3, 4]->Array.map(index => index + side * 4)->Array.filter(id => id != safe)
      let atMs = Int.toFloat(300 + (wave * 2 + side) * 2000)
      sources->Array.forEachWithIndex((source, index) => {
        let target =
          previous.contents->Array.get(index)->Option.getOrThrow(~message="Missing preceding sword")
        let id = wave == 0 && side == 0 ? "0117" : "0118"
        events->Array.push((atMs, swordTether(atMs, id, source, target)))->ignore
      })
      previous := sources
    }
  }
  events
}
let startSwords = () => report([F.line(100.0, cast("9616"))], ())
let replySwords = (run: Driver.driver, ~positions=swordPositions, ~atMs=150.0, ()) =>
  run.reply(atMs, run.request(None), PositionQuery.Positions({positions, sampledAtMs: 150.0}))
type swordRun = {current: SessionFrame.t, frames: array<SessionFrame.t>}
let replaySwords = (run: Driver.driver, x, ~events=swordTethers(), ()): swordRun => {
  run.log(200.0, swordTower(x))->ignore
  let from = run.frames->Array.length
  events->Array.forEach(((atMs, line)) => run.log(atMs, line)->ignore)
  {current: run.session, frames: run.frames->Array.slice(~start=from)}
}

let sunrisePositions: array<position> = [
  {actorId: "40000020", x: 100.0, y: 145.0, heading: 0.0, sampledAtMs: 600.0},
  {actorId: "40000010", x: 120.0, y: 145.0, heading: 0.0, sampledAtMs: 600.0},
  {actorId: "40000011", x: 120.0, y: 185.0, heading: 0.0, sampledAtMs: 600.0},
  {actorId: "40000012", x: 80.0, y: 185.0, heading: 0.0, sampledAtMs: 600.0},
  {actorId: "40000013", x: 80.0, y: 145.0, heading: 0.0, sampledAtMs: 600.0},
]
let sunriseCannons = atMs =>
  ["40000010", "40000011", "40000012", "40000013"]->Array.mapWithIndex((id, index) => {
    let count = mod(index, 2) == 0 ? "2F5" : "2F4"
    let gain = Input.gain("B9A", boss, F.actor(id, "Wicked Replica"), Some(count), None)
    F.line(atMs +. Int.toFloat(index), gain)
  })
let sunrise = (~effect="FA0", ~seconds=23.0, ~job=23, ~positions=true, ()) => {
  let observed = positions
    ? sunrisePositions->Array.map(actor => F.line(300.0, position(actor.actorId, actor.x, actor.y)))
    : []
  [
    F.line(10.0, "261 105:Change:10000001:Job:" ++ Int.toString(job)),
    F.line(100.0, cast("9622")),
    F.line(200.0, Input.gain(effect, boss, player, Some("00"), Some(seconds))),
  ]
  ->Array.concat(observed)
  ->Array.concat([F.line(350.0, "273 111:40000020:003F:1C:0:0:0")])
  ->Array.concat(sunriseCannons(400.0))
  ->Array.concat([F.pause(603.0)])
}
let nextSunrise = () => {
  let angle = Float.toString(CompassGeometry.pi /. 4.0)
  [F.line(2000.0, `270 10E:40000020:${angle}:00:0001:100:145:0`)]
  ->Array.concat(sunriseCannons(2500.0))
  ->Array.concat([F.pause(2703.0)])
}
