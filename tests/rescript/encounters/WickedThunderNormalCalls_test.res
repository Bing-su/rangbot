module F = LightHeavyweightFixture
module Fixture = WickedThunderNormalFixture
open F

let verify = (title, run) => check(Fixture.raid, title, run)
let pi = Math.Constants.pi
let run = Fixture.run
let cast = Fixture.cast
let position = Fixture.position
let cleave = Fixture.cleave
let witch = Fixture.witch
let hit = Fixture.action
let gain = count => Input.gain("B9A", Fixture.boss, Fixture.boss, Some(count), None)
let marker = (id, ~target=Fixture.player, ()) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
let previous = (result: Driver.driver) =>
  result.frames->Array.slice(~start=0, ~end=-1)->Array.flatMap(frame => frame.alerts)

[
  ("92AD", 3, 14400),
  ("92B0", 3, 14400),
  ("9B4F", 4, 18900),
  ("9B55", 4, 18900),
  ("9B56", 5, 23200),
  ("9B57", 5, 23200),
]->Array.forEach(((id, count, durationMs)) =>
  verify("collects all " ++ id ++ " blasts before warning", () => {
    let charges = Array.fromInitializer(
      ~length=count,
      index => line(Int.toFloat(200 + index * 100), gain(mod(index, 2) == 0 ? "2D3" : "2D4")),
    )
    let result = run([line(100.0, cast(id))]->Array.concat(charges))
    equal(previous(result), [])
    partial(
      result.session.alerts,
      [
        {
          "messageKey": "sequence" ++ Int.toString(count),
          "severity": "info",
          "durationMs": durationMs,
          "values": {"dir1": "S", "dir2": "N"},
        },
      ],
    )
  })
)
verify(
  "advances one blast per multi-target hit and changes severity only when changing sides",
  () => {
    let (first, late) = Input.twoTargetRows("92AF", Fixture.boss, "0012")
    let result = run([
      line(100.0, cast("92AD")),
      line(200.0, gain("2D3")),
      line(300.0, gain("2D3")),
      line(400.0, gain("2D4")),
      line(1000.0, first),
      line(2050.0, late),
      line(2100.0, hit("92AF")),
      line(3200.0, hit("92AF")),
    ])
    partial(
      alerts(result, 8),
      [{"messageKey": "global.dirS", "severity": "info", "durationMs": 2000}],
    )
    equal(alerts(result, 9), [])
    partial(alerts(result, 10), [{"messageKey": "global.dirN", "severity": "alert"}])
    equal(result.session.alerts, [])
  },
)
verify("does not collect uninitialized statuses or keep a previous blast sequence", () => {
  let result = run([
    line(100.0, gain("2D3")),
    line(200.0, cast("92AD")),
    line(300.0, gain("2D3")),
    line(400.0, cast("9B4F")),
    line(500.0, gain("2D4")),
    line(600.0, gain("2D4")),
    line(700.0, gain("2D4")),
    line(800.0, gain("2D4")),
  ])
  partial(
    result.session.alerts,
    [{"messageKey": "sequence4", "values": {"dir1": "N", "dir2": "N", "dir3": "N", "dir4": "N"}}],
  )
})
[
  ("92BC", "global.goLeft"),
  ("92BE", "global.goLeft"),
  ("92BD", "global.goRight"),
  ("92BF", "global.goRight"),
]->Array.forEach(((id, messageKey)) =>
  verify("uses boss-relative directions for opening " ++ id, () =>
    partial(
      run([line(100.0, cast(id))]).session.alerts,
      [{"messageKey": messageKey, "durationMs": 7300}],
    )
  )
)
verify("uses heading arriving within the clone delay and consumes an opening cleave", () => {
  let result = run([
    line(100.0, cleave("40000002", "left")),
    line(200.0, position("40000002", pi)),
    pause(600.0),
    line(1200.0, cleave("40000003", "right")),
    line(1300.0, position("40000003", pi)),
    pause(1700.0),
  ])
  partial(alerts(result, 6), [{"messageKey": "sequence1", "values": {"dir1": "E"}}])
  partial(result.session.alerts, [{"messageKey": "sequence1", "values": {"dir1": "W"}}])
})
verify("reports missing heading without inventing a clone direction", () => {
  let current = run([line(100.0, cleave("40000002", "left")), pause(600.0), pause(1601.0)]).session
  equal(current.alerts, [])
  equal(current.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"), true)
})
verify("acquires a clone's missing heading without extending the original warning expiry", () => {
  let test = Fixture.driver("r4n-heading")
  test.log(0.0, "260 104:1:0:1:1")->ignore
  test.log(0.0, "260 104:1:1:1:1")->ignore
  test.log(50.0, "261 105:Change:40000002:PosX:100:PosY:100:PosZ:0")->ignore
  test.log(100.0, cleave("40000002", "left"))->ignore
  equal(test.tick(600.0).alerts, [])
  let request = test.request(None)
  partial(request, {"actorIds": ["40000002"], "required": ["heading"]})
  let reply = Fixture.positionReply([Fixture.sample("40000002", 610.0, Some(pi))])
  partial(
    test.reply(620.0, request, reply).alerts,
    [{"messageKey": "sequence1", "dueMs": 620, "durationMs": 7280, "values": {"dir1": "E"}}],
  )
  equal(test.failures, [])
})
verify(
  "collects four distinct clones and excludes the two previewed hits from the boss combo",
  () => {
    let result = run([
      line(0.0, cast("92BC")),
      pause(1000.0),
      line(1100.0, cast("92BD")),
      pause(2100.0),
      line(2200.0, position("40000002", 0.0)),
      line(2201.0, cleave("40000002", "left")),
      line(2300.0, position("40000003", pi /. 2.0)),
      line(2301.0, cleave("40000003", "left")),
      pause(2801.0),
      line(2900.0, position("40000004", pi)),
      line(2901.0, cleave("40000004", "left")),
      line(3000.0, position("40000005", pi)),
      line(3001.0, cleave("40000005", "right")),
      line(3100.0, position(Fixture.boss.id, 0.0)),
      line(3200.0, cast("92BC")),
    ])
    partial(alerts(result, 12), [{"messageKey": "twice", "values": {"dir": "SW"}}])
    partial(
      result.session.alerts,
      [{"messageKey": "sequence3", "values": {"dir1": "E", "dir2": "W", "dir3": "E"}}],
    )
    equal(result.failures, [])
  },
)
verify(
  "ignores central Witch Hunt casts and resets its first point between successive waves",
  () => {
    let result = run([
      line(100.0, witch(100.009, 100.009)),
      line(200.0, witch(95.0, 95.0)),
      line(300.0, witch(105.0, 95.0)),
      line(400.0, witch(105.0, 105.0)),
      line(16000.0, witch(80.0, 80.0)),
      line(16100.0, witch(120.0, 80.0)),
    ])
    partial(alerts(result, 6), [{"messageKey": "outToIn", "values": {"dir": "SW"}}])
    equal(alerts(result, 7), [])
    partial(result.session.alerts, [{"messageKey": "inToOut", "values": {"dir": "N"}}])
  },
)
["00A1", "013C"]->Array.forEach(id =>
  verify("keeps stack marker " ++ id ++ " target identities distinct", () => {
    partial(
      run([line(100.0, marker(id, ()))]).session.alerts,
      [{"messageKey": "global.stackOnYou"}],
    )
    partial(
      run([line(100.0, marker(id, ~target=actor("10000002", "Player"), ()))]).session.alerts,
      [{"messageKey": "global.stackOnPlayer"}],
    )
  })
)
verify("suppresses spread packets and identifies a targeted tankbuster", () => {
  let result = run([
    line(100.0, marker("0159", ())),
    line(101.0, marker("0159", ())),
    line(200.0, marker("01D7", ())),
  ])
  partial(alerts(result, 4), [{"messageKey": "global.spread"}])
  equal(alerts(result, 5), [])
  partial(result.session.alerts, [{"messageKey": "global.tankBusterOnYou"}])
})
["92AC", "92AB"]->Array.forEach(id =>
  verify("matches literal English and Korean boss names for " ++ id, () =>
    ["Wicked Thunder", "위키드 선더"]->Array.forEach(
      name =>
        equal(
          run([line(100.0, Input.action(id, boss(name), None))]).session.alerts->Array.length,
          1,
        ),
    )
  )
)
let wipe = "Director 21:80034E6C:4000000F:4CF:00:00:00"
verify(
  "keeps disabled Bewitching Flight guidance inactive and clears pending clone work on wipe",
  () => {
    let result = run([
      line(100.0, cast("8DE4")),
      line(200.0, cast("8DE6")),
      line(300.0, cleave("40000002", "left")),
      line(400.0, wipe),
      pause(800.0),
    ])
    equal(result.alerts, [])
  },
)
verify("does not reuse a removed clone's heading after its actor ID is recycled", () => {
  let current = run([
    line(0.0, "261 105:Add:40000002:PosX:100:PosY:100:PosZ:0:Heading:3.14159"),
    line(100.0, cleave("40000002", "left")),
    line(200.0, "261 105:Remove:40000002"),
    line(300.0, "261 105:Add:40000002:PosX:100:PosY:100:PosZ:0:Heading:0"),
    pause(600.0),
  ]).session
  equal(current.alerts, [])
  partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
})
verify("drops an incomplete Witch Hunt pair before the next wave", () => {
  let current = run([
    line(100.0, witch(95.0, 95.0)),
    line(16000.0, witch(80.0, 80.0)),
    line(16100.0, witch(120.0, 80.0)),
  ]).session
  partial(current.alerts, [{"messageKey": "inToOut", "values": {"dir": "N"}}])
})
["92AD", "92B0", "9B4F", "9B55"]->Array.forEach(id =>
  verify("restores pre-second-cleave progress at " ++ id, () => {
    let result = run([
      line(100.0, hit(id)),
      line(1000.0, cast("92BC")),
      pause(2000.0),
      line(2100.0, position("40000002", pi)),
      line(2200.0, cleave("40000002", "left")),
      pause(2700.0),
      line(2800.0, position("40000003", pi /. 2.0)),
      line(2900.0, cleave("40000003", "right")),
      pause(3400.0),
    ])
    equal(alerts(result, 9), [])
    partial(result.session.alerts, [{"messageKey": "twice", "values": {"dir": "NE"}}])
  })
)
["9B56", "9B57", "92AA"]->Array.forEach(id =>
  verify("restores grouped clones at " ++ id ++ " without prior boss cleaves", () => {
    let result = run([
      line(100.0, hit(id)),
      line(200.0, hit("92AD")),
      line(300.0, position("40000002", pi)),
      line(400.0, cleave("40000002", "left")),
      pause(900.0),
      line(1000.0, position("40000003", pi /. 2.0)),
      line(1100.0, cleave("40000003", "right")),
      pause(1600.0),
    ])
    equal(previous(result), [])
    partial(
      result.session.alerts,
      [{"messageKey": "twice", "dueMs": 1600, "durationMs": 7300, "values": {"dir": "NE"}}],
    )
  })
)
["wipe", "unrelated source"]->Array.forEach(boundary =>
  verify("does not retain grouped progress after " ++ boundary, () => {
    let source = boundary == "wipe" ? Fixture.boss : actor("40000009", "Other")
    let restart =
      boundary == "wipe"
        ? [
            line(200.0, "Director 21:80000000:4000000F:00:00:00:00"),
            line(210.0, "260 104:1:0:1:1"),
            line(220.0, "260 104:1:1:1:1"),
          ]
        : []
    let result = run(
      [line(100.0, Input.action("9B56", source, None))]
      ->Array.concat(restart)
      ->Array.concat([
        line(300.0, position("40000002", pi)),
        line(400.0, cleave("40000002", "left")),
        pause(900.0),
      ]),
    )
    partial(
      result.session.alerts,
      [{"messageKey": "sequence1", "dueMs": 900, "values": {"dir1": "E"}}],
    )
  })
)

verify(
  "Witch Hunt expires an incomplete pair and starts suppression at the successful pair",
  () => {
    let fight = Fixture.driver("r4n-witch")
    equal(fight.log(100.0, witch(95.0, 95.0)).alerts, [])
    equal(fight.log(15100.0, witch(80.0, 80.0)).alerts, [])
    partial(fight.log(15200.0, witch(120.0, 80.0)).alerts, [{"messageKey": "inToOut"}])
    equal(fight.log(30199.0, witch(80.0, 80.0)).alerts, [])
    equal(fight.log(30200.0, witch(95.0, 95.0)).alerts, [])
    partial(fight.log(30300.0, witch(105.0, 95.0)).alerts, [{"messageKey": "outToIn"}])
  },
)

verify(
  "the first hit closes an incomplete blast sequence without discarding the next known side",
  () => {
    let fight = Fixture.driver("r4n-partial")
    fight.log(100.0, cast("9B4F"))->ignore
    fight.log(200.0, gain("2D3"))->ignore
    fight.log(300.0, gain("2D4"))->ignore
    partial(
      fight.log(400.0, hit("92AF")).alerts,
      [{"messageKey": "global.dirN", "severity": "alert"}],
    )
    equal(fight.log(500.0, gain("2D3")).alerts, [])
    equal(fight.log(1600.0, hit("92AF")).alerts, [])
  },
)

verify("collects a new blast sequence while duplicate cannon hits are suppressed", () => {
  let fight = Fixture.driver("r4n-restart")
  fight.log(100.0, hit("92AF"))->ignore
  fight.log(200.0, cast("92AD"))->ignore
  fight.log(300.0, gain("2D3"))->ignore
  fight.log(400.0, gain("2D4"))->ignore
  equal(fight.log(500.0, hit("92AF")).alerts, [])
  partial(fight.log(600.0, gain("2D3")).alerts, [{"messageKey": "sequence3"}])
  partial(fight.log(1100.0, hit("92AF")).alerts, [{"messageKey": "global.dirN"}])
})
