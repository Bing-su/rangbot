module F = LightHeavyweightFixture
module Fixture = BruteBomberSavageFixture
open F

let raid = "r3s"
let verify = (title, run) => check(raid, title, run)
let boss = Fixture.boss
let player = Fixture.player
let opening = [zone(1.0, "4CE"), F.player(2.0, 0.0, player.id, player.name)]
let run = inputs => withInputs(raid, opening->Array.concat(inputs), ())
let cast = id => F.cast(3.0, 100.0, id, boss, None, None)
let tether = F.log(3.0, 100.0, Fixture.tether)
let position = sampledAtMs => PositionQuery.Positions({
  positions: [{actorId: "40000002", sampledAtMs, x: 100.0, y: 80.0}],
})
let tagTeam = (inputs, extra) =>
  withInputs(
    raid,
    [zone(1.0, "4CE")]->Array.concat(inputs->Array.map(Driver.wire))->Array.concat(extra),
    (),
  )
let safe = (run: Driver.driver) =>
  run.alerts->Array.filter(alert => alert.messageKey->String.startsWith("safe"))

[
  ("93D8", "outSpread"),
  ("93D9", "inSpread"),
  ("93DE", "awaySpread"),
  ("93DF", "knockbackSpread"),
  ("93DA", "outPartners"),
  ("93DB", "inPartners"),
  ("93E0", "awayPartners"),
  ("93E1", "knockbackPartners"),
  ("9425", "global.aoe"),
  ("93FE", "global.getBehind"),
  ("9752", "specialSpread"),
  ("940A", "specialPartners"),
]->Array.forEach(((id, messageKey)) =>
  verify("preserves the info warning for " ++ id ++ " in both log languages", () => {
    ["Brute Bomber", "브루트 봄버"]->Array.forEach(
      name => {
        let current = run([F.cast(3.0, 100.0, id, F.boss(name), None, None)]).session
        partial(current.alerts, [{"messageKey": messageKey, "severity": "info"}])
        equal(current.contentFailures, [])
      },
    )
  })
)
[("first", 9000.0), ("two", 12000.0), ("all", 15000.0)]->Array.forEach(((option, delay)) =>
  verify("warns for " ++ option ++ " towers at the configured deadline", () => {
    let result = withInputs(
      raid,
      opening->Array.concat([cast("93FB"), tick(4.0, delay +. 99.0), tick(5.0, delay +. 100.0)]),
      ~sourceId="test",
      ~context={
        logLanguage: "unknown",
        options: dict{"dt-raid-r3s.barbarousBarrageKnockback": option},
      },
      (),
    )
    equal(alerts(result, 3), [])
    partial(result.session.alerts, [{"messageKey": "global.knockback", "severity": "info"}])
  })
)
verify("keeps the default knockback option silent", () =>
  equal(run([cast("93FB"), tick(4.0, 20000.0)]).alerts, [])
)
[
  ("FB8", 40.0, "shortFuse", "info"),
  ("FB9", 10.0, "longFuse", "info"),
  ("FB4", 29.99, "shortFuse", "alert"),
  ("FB4", 30.0, "longFuse", "alert"),
]->Array.forEach(((id, duration, key, severity)) =>
  verify("handles " ++ id ++ " at " ++ Float.toString(duration) ++ " seconds only on self", () => {
    let gain = target => Input.gain(id, boss, target, Some("00"), Some(duration))
    let result = run([
      F.log(3.0, 100.0, gain(player)),
      F.log(4.0, 200.0, gain(actor("10000002", "Player"))),
    ])
    partial(alerts(result, 2), [{"messageKey": key, "severity": severity}])
    equal(result.session.alerts, [])
  })
)
[("9752", "global.spread"), ("940A", "global.stackWithPartner")]->Array.forEach(((id, key)) =>
  verify("delivers " ++ id ++ " reminder after 20 seconds and cancels on wipe", () => {
    partial(
      run([cast(id), tick(4.0, 20100.0)]).session.alerts,
      [{"messageKey": key, "durationMs": 7000}],
    )
    equal(
      run([
        cast(id),
        F.log(4.0, 200.0, "Director 21:80034E6C:4000000F:4CE:00:00:00"),
        tick(5.0, 20100.0),
      ]).session.alerts,
      [],
    )
  })
)
verify("warns for a shared tankbuster on self", () =>
  partial(
    run([F.cast(3.0, 100.0, "9423", boss, Some(player), None)]).session.alerts,
    [{"messageKey": "global.sharedTankBusterOnYou"}],
  )
)
verify("does not fabricate tower directions from absent cast coordinates", () => {
  let result = run([
    F.log(3.0, 100.0, "StartsCasting 14:40000001:Brute Bomber:9AE8:Action:E0000000::10.0::::"),
  ]).session
  equal(result.alerts, [])
  partial(result.ruleTrace, [{"reason": "insufficientEvidence"}])
})
[(false, false), (true, false), (true, true)]->Array.forEach(((second, mistFirst)) =>
  verify(
    "resolves Tag Team second=" ++
    Bool.toString(second) ++
    " mistFirst=" ++
    Bool.toString(mistFirst) ++ " without a phase counter",
    () => {
      let inputs = Fixture.tagTeam(~second, ~mistFirst, ())
      let result = tagTeam(inputs, [tick(Int.toFloat(inputs->Array.length + 2), 300.0)])
      partial(
        result.alerts->Array.find(alert => alert.messageKey == "tethered"),
        {"values": {"dir": "N"}},
      )
      let values = second
        ? dict{"first": "NW", "last": "SW"}
        : dict{"first": "N", "second": "NW", "last": "SW"}
      partial(
        safe(result),
        [
          {
            "messageKey": second ? "safeOne" : "safeTwo",
            "durationMs": second ? 12700 : 10700,
            "values": values,
          },
        ],
      )
      equal(result.failures, [])
    },
  )
)
verify("clears old clone evidence at the next Tag Team and ignores duplicate clone casts", () => {
  let inputs = Fixture.tagTeam()
  let last = inputs->Array.get(inputs->Array.length - 1)->Option.getOrThrow
  let result = tagTeam(inputs, [])
  result.next(Driver.wire({"kind": "log", "elapsedMs": 200, "line": last.line}))->ignore
  result.log(300.0, Fixture.startCast)->ignore
  result.log(400.0, Fixture.mist)->ignore
  result.tick(500.0)->ignore
  equal(safe(result)->Array.length, 1)
  partial(result.session.ruleTrace, [{"reason": "insufficientEvidence"}])
})
[
  ("positions", position(200.0)),
  ("unavailable", PositionQuery.UnavailableReply({})),
]->Array.forEach(((kind, reply)) =>
  verify("handles tether position query " ++ kind, () => {
    let run = run([tether])
    let frame = run.reply(200.0, run.request(None), reply)
    partial(
      frame.alerts,
      kind == "positions" ? [{"messageKey": "tethered", "values": {"dir": "N"}}] : [],
    )
    equal(
      frame.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"),
      kind == "unavailable",
    )
  })
)
verify("resolves clone ownership before an unavailable tether-position reply", () => {
  let run = run([])
  run.log(100.0, Fixture.tether)->ignore
  let request = run.request(None)
  Fixture.tagTeam()
  ->Array.slice(~start=-2)
  ->Array.forEach(input =>
    run.next(Driver.wire({"kind": "log", "elapsedMs": 200, "line": input.line}))->ignore
  )
  partial(
    run.session.alerts,
    [
      {
        "messageKey": "safeTwo",
        "dueMs": 200,
        "durationMs": 10700,
        "values": {"first": "N", "second": "NW", "last": "SW"},
      },
    ],
  )
  equal(run.reply(300.0, request, PositionQuery.UnavailableReply({})).alerts, [])
  equal(run.failures, [])
})
[true, false]->Array.forEach(accepted =>
  verify(
    "cancels a pending tether query only for an accepted Tag Team (boss=" ++
    Bool.toString(accepted) ++ ")",
    () => {
      let run = run([tether])
      let request = run.request(None)
      let source = accepted ? boss : actor("40000003", "Other")
      run.log(200.0, Input.cast("93E7", source, None, None))->ignore
      let frame = run.reply(300.0, request, position(300.0))
      partial(
        frame.alerts,
        accepted ? [] : [{"messageKey": "tethered", "dueMs": 300, "values": {"dir": "N"}}],
      )
    },
  )
)
verify("does not reuse a first Tag Team result after a wipe", () => {
  let result = tagTeam(Fixture.tagTeam(), [])
  result.log(300.0, "Director 21:80034E6C:4000000F:4CE:00:00:00")->ignore
  result.log(400.0, Fixture.mist)->ignore
  result.tick(500.0)->ignore
  equal(result.session.alerts, [])
  partial(result.session.ruleTrace, [{"reason": "insufficientEvidence"}])
})
verify("does not resolve new clones with a mist queued before Tag Team reset", () => {
  let run = run([])
  run.log(100.0, Fixture.mist)->ignore
  run.log(150.0, Fixture.startCast)->ignore
  // Supply only the new wave's position, tether and casts. Its mist comes later.
  Fixture.tagTeam(~second=true, ())
  ->Array.slice(~start=2, ~end=-1)
  ->Array.forEach(input =>
    run.next(Driver.wire({"kind": "log", "elapsedMs": 160, "line": input.line}))->ignore
  )
  equal(run.tick(200.0).alerts, [])
  run.log(300.0, Fixture.mist)->ignore
  partial(
    run.tick(400.0).alerts,
    [
      {
        "messageKey": "safeOne",
        "dueMs": 400,
        "durationMs": 12700,
        "values": {"first": "NW", "last": "SW"},
      },
    ],
  )
})

verify("replaces the Special reminder even on its open deadline", () => {
  let result = run([
    cast("940A"),
    F.cast(4.0, 20100.0, "9752", boss, None, None),
    tick(5.0, 20100.0),
    tick(6.0, 40100.0),
  ])
  partial(
    result.alerts,
    [
      {"messageKey": "specialPartners"},
      {"messageKey": "specialSpread"},
      {"messageKey": "global.spread"},
    ],
  )
})
