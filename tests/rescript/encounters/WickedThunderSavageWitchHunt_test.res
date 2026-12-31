module F = LightHeavyweightFixture
module Raid = WickedThunderSavageFixture
open F

@get external duration: SessionFrame.alert => option<float> = "durationMs"
let verify = (title, run) => check(Raid.raid, title, run)
let cast = Raid.cast
let run = (events, ~strategy="none", ()) =>
  Raid.report(
    events,
    ~sourceId="test",
    ~context={
      logLanguage: "unknown",
      options: dict{"dt-raid-r4s.witchHunt": strategy},
    },
    (),
  )
let bait = count => Input.gain("B9A", Raid.boss, Raid.boss, Some(count), None)
let burst = x => "263 107:40000002:95EA:" ++ Float.toString(x) ++ ":100:0:0"
let beforeLast = (result: Driver.driver) => alerts(result, result.frames->Array.length - 2)
let reminders = all =>
  all->Array.filter((alert: SessionFrame.alert) => alert.messageKey == "witchStep")
let field = (alert: SessionFrame.alert, key) =>
  alert.values->Option.flatMap(values => values->Dict.get(key))

[(89.0, "in"), (90.0, "out"), (110.0, "out"), (111.0, "in")]->Array.forEach(((x, inOut)) =>
  verify(
    "derives burst safety from x=" ++
    Float.toString(x) ++ " and consumes it after Electrifying Witch Hunt",
    () => {
      let result = run(
        [line(100.0, burst(x)), line(200.0, cast("95E5")), line(300.0, cast("95E5"))],
        (),
      )
      partial(alerts(result, 3), [{"messageKey": "electrifying", "values": {"inOut": inOut}}])
      partial(result.session.alerts, [{"messageKey": "spreadAvoid"}])
    },
  )
)
[
  ("2F6", false, "near"),
  ("2F6", true, "far"),
  ("2F7", false, "far"),
  ("2F7", true, "near"),
]->Array.forEach(((count, forked, distance)) =>
  verify("combines " ++ count ++ " bait with forked lightning " ++ Bool.toString(forked), () => {
    let evidence = forked
      ? [line(250.0, Input.gain("24B", Raid.boss, Raid.player, None, None))]
      : []
    let result = run(
      [line(100.0, burst(120.0)), line(200.0, bait(count))]
      ->Array.concat(evidence)
      ->Array.concat([line(300.0, cast("95DE")), pause(499.0), pause(500.0)]),
      (),
    )
    equal(beforeLast(result), [])
    partial(
      result.session.alerts,
      [{"messageKey": "basicWitch", "values": {"inOut": "in", "distance": distance}}],
    )
  })
)
verify("does not guess basic Witch Hunt safety from absent evidence", () => {
  let result = run([line(100.0, cast("95DE")), pause(300.0)], ())
  equal(result.session.alerts, [])
  equal(result.session.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"), true)
})
["95E0", "95E1"]->Array.forEach(id =>
  verify("keeps " ++ id ++ " reminders independent of later bait observations", () => {
    let result = run(
      [
        line(100.0, cast("95DE")),
        pause(300.0),
        line(400.0, bait("2F6")),
        line(1000.0, cast(id)),
        line(1100.0, bait("2F7")),
        pause(1200.0),
        pause(8000.0),
        pause(15000.0),
        line(17000.0, bait("2F7")),
        pause(18400.0),
        pause(21800.0),
      ],
      (),
    )
    let alerts = reminders(result.alerts)
    let order = id == "95E0" ? ["out", "in", "out", "in"] : ["in", "out", "in", "out"]
    equal(alerts->Array.map(alert => field(alert, "inOut")), order)
    equal(alerts->Array.map(alert => field(alert, "bait")), ["near", "far", "near", "far"])
    equal(alerts->Array.map(duration), [Some(7000.0), Some(3200.0), Some(3200.0), Some(3200.0)])
  })
)
[
  ("2F6", ["tank", "healer", "melee", "ranged"]),
  ("2F7", ["healer", "tank", "ranged", "melee"]),
]->Array.forEach(((count, expected)) =>
  verify("uses DN role order for " ++ count, () => {
    let result = run(
      [
        line(100.0, bait(count)),
        line(1000.0, cast("95E1")),
        pause(1200.0),
        pause(8000.0),
        pause(15000.0),
        pause(18400.0),
        pause(21800.0),
      ],
      ~strategy="DN",
      (),
    )
    let observed = result.frames->Array.flatMap(frame => frame.alerts)->reminders
    equal(observed->Array.map(alert => field(alert, "bait")), expected)
  })
)
verify("retains cast-derived in/out while explicitly marking absent bait unknown", () => {
  let result = run([line(1000.0, cast("95E1")), pause(1200.0), pause(8000.0)], ())
  partial(
    result.session.alerts,
    [{"messageKey": "witchStep", "values": {"inOut": "in", "bait": "unknown"}}],
  )
})
verify("cancels pending reminders on wipe and resets burst and bait evidence", () => {
  let result = run(
    [
      line(100.0, burst(120.0)),
      line(200.0, bait("2F6")),
      line(1000.0, cast("95E0")),
      pause(1200.0),
      line(2000.0, "Director 21:80034E6C:4000000F:4D0:00:00:00"),
      pause(8000.0),
      line(9000.0, cast("95E5")),
    ],
    (),
  )
  equal(beforeLast(result), [])
  partial(result.session.alerts, [{"messageKey": "spreadAvoid"}])
})
verify("warns for Soulshock four seconds ahead for the whole nine-second sequence", () => {
  let result = run(
    [line(0.0, "260 104:0:0:1:1"), line(0.0, "260 104:0:1:1:1"), pause(371199.0), pause(371200.0)],
    (),
  )
  equal(beforeLast(result), [])
  partial(
    result.session.alerts,
    [{"messageKey": "global.bigAoe", "severity": "info", "durationMs": 13000}],
  )
})
verify("keeps every reminder's order and original due time on a late tick", () => {
  let result = run(
    [line(100.0, bait("2F6")), line(1000.0, cast("95E1")), pause(1200.0), pause(19000.0)],
    ~strategy="DN",
    (),
  )
  partial(
    result.session.alerts,
    [
      {"messageKey": "witchStep", "dueMs": 8000, "values": {"inOut": "in", "bait": "tank"}},
      {"messageKey": "witchStep", "dueMs": 15000, "values": {"inOut": "out", "bait": "healer"}},
      {"messageKey": "witchStep", "dueMs": 18400, "values": {"inOut": "in", "bait": "melee"}},
    ],
  )
})
verify("cancels the entire Witch Hunt sequence after input loss", () => {
  let result = withInputs(
    Raid.raid,
    Raid.inputs([
      line(100.0, bait("2F6")),
      line(1000.0, cast("95E1")),
      pause(1200.0),
    ])->Array.concat([
      Driver.wire({"kind": "sourceLost", "sequence": 6, "elapsedMs": 2000}),
      tick(7.0, 22000.0),
    ]),
    (),
  )
  equal(result.session.alerts, [])
})

verify("Basic Witch Hunt consumes the burst before Electrifying Witch Hunt", () => {
  let result = run(
    [
      line(100.0, burst(120.0)),
      line(200.0, bait("2F6")),
      line(300.0, cast("95DE")),
      pause(500.0),
      line(600.0, cast("95E5")),
    ],
    (),
  )
  partial(result.session.alerts, [{"messageKey": "spreadAvoid"}])
})
