module F = LightHeavyweightFixture
module Raid = WickedThunderSavageFixture
open F

let verify = (title, run) => check(Raid.raid, title, run)
let run = events => Raid.report(events, ())
let cast = Raid.cast
let condenser = (~target=Raid.player, seconds) =>
  Input.gain("F9F", Raid.boss, target, Some("00"), Some(seconds))
let hit = () => Raid.hit("9786", Raid.player, ())
let beforeLast = (result: Driver.driver) => alerts(result, result.frames->Array.length - 2)
let insufficient = (result: Driver.driver) =>
  equal(result.session.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"), true)
let observedPull = [line(0.0, "260 104:1:0:1:1"), line(10.0, "260 104:1:1:1:1")]

verify("requires an observed pull to identify the opening Electrope Edge cardinals", () => {
  let result = run([line(0.0, "260 104:1:1:1:1"), line(100.0, cast("95C5"))])
  equal(result.session.alerts, [])
  insufficient(result)
})
verify("keeps immediate opening guidance after an observed pull", () => {
  let result = run(observedPull->Array.concat([line(100.0, cast("95C5"))]))
  partial(
    result.session.alerts,
    [{"messageKey": "electropeCardinals", "dueMs": 100, "durationMs": 3000}],
  )
})
verify("recovers player guidance from mines without their opening cast or resolution", () => {
  let result = run([
    line(100.0, Raid.mine("40000010", Some(90.0), Some(90.0), ())),
    line(1000.0, cast("95C5")),
  ])
  partial(
    result.session.alerts,
    [{"messageKey": "electropeProtean", "dueMs": 1000, "durationMs": 3000}],
  )
})
[("95EC", "NW"), ("95ED", "NE")]->Array.forEach(((spark, dir)) =>
  verify(`combines ${spark} with one-hit mines and a late star status`, () => {
    let result = run(Raid.mines(~spark, ()))
    partial(
      result.session.alerts,
      [{"messageKey": "electropeMine", "values": {"dir": dir, "mech": "partners"}}],
    )
    equal(beforeLast(result), [])
  })
)
verify("deduplicates a mine hit seen as both single-target and multi-target", () => {
  let events = Raid.mines()
  let duplicate = Raid.hit("95C7", actor("40000010", "Electromine"), ~multi=true, ())
  let result = run(
    events
    ->Array.slice(~start=0, ~end=7)
    ->Array.concat([line(1001.0, duplicate)])
    ->Array.concat(events->Array.slice(~start=7)),
  )
  partial(result.session.alerts, [{"values": {"dir": "NW"}}])
})
[2, 6, 9]->Array.forEach(missing =>
  verify("requires mine observation " ++ Int.toString(missing), () => {
    let result = run(Raid.mines()->Array.filterWithIndex((_, index) => index != missing))
    equal(result.session.alerts, [])
    insufficient(result)
  })
)
verify("consumes mine and star evidence before the next spark", () => {
  let result = run(Raid.mines()->Array.concat([line(6000.0, cast("95EC")), pause(6200.0)]))
  equal(result.session.alerts, [])
})
verify("selects the player variant on the second cast after mine evidence is consumed", () => {
  let result = run(Raid.mines()->Array.concat([line(6000.0, cast("95C5"))]))
  partial(result.session.alerts, [{"messageKey": "electropeProtean"}])
})
verify("recognizes the player phase even when the first Electrope Edge cast was missed", () => {
  let result = run(Raid.mines()->Array.slice(~start=1)->Array.concat([line(6000.0, cast("95C5"))]))
  partial(result.session.alerts, [{"messageKey": "electropeProtean"}])
})
[(30.0, "condenserShort"), (30.1, "condenserLong")]->Array.forEach(((seconds, key)) =>
  verify(
    "classifies " ++
    Float.toString(seconds) ++ " seconds and collects names during the initial delay",
    () => {
      let same = actor("10000002", "Same Player")
      let other = actor("10000003", "Other Group")
      let result = run([
        line(100.0, condenser(seconds)),
        line(200.0, condenser(~target=same, seconds)),
        line(300.0, condenser(~target=same, seconds)),
        line(400.0, condenser(~target=other, seconds == 30.0 ? 40.0 : 20.0)),
        pause(599.0),
        pause(600.0),
      ])
      equal(beforeLast(result), [])
      partial(result.session.alerts, [{"messageKey": key, "values": {"same": "Same Player"}}])
    },
  )
)
[(20.0, 2), (40.0, 3)]->Array.forEach(((seconds, stacks)) =>
  verify(
    "counts hits and the long-only extra stack for " ++ Float.toString(seconds) ++ " seconds",
    () => {
      let due = 100.0 +. seconds *. 1000.0 -. 7000.0
      let result = run([
        line(100.0, condenser(seconds)),
        pause(600.0),
        line(1000.0, hit()),
        line(1001.0, hit()),
        line(2500.0, hit()),
        pause(due -. 1.0),
        pause(due),
      ])
      equal(beforeLast(result), [])
      partial(
        result.session.alerts,
        [{"messageKey": "condenserSpread", "values": {"stacks": stacks}}],
      )
    },
  )
)
["95EC", "95ED"]->Array.forEach(spark =>
  verify(`preserves the long-debuff reminder and both star choices for ${spark}`, () => {
    [("2F0", "partners"), ("2F1", "spread")]->Array.forEach(
      ((star, mech)) => {
        let result = run([
          line(100.0, condenser(40.0)),
          pause(600.0),
          line(1000.0, hit()),
          line(2500.0, hit()),
          line(3000.0, cast(spark)),
          line(3100.0, Input.gain("B9A", Raid.boss, Raid.boss, Some(star), None)),
          pause(3200.0),
        ])
        partial(
          result.session.alerts,
          [
            {
              "messageKey": "electropePlayerLong",
              "values": {"dir": spark == "95EC" ? "W" : "E", "mech": mech, "stacks": 3},
            },
          ],
        )
      },
    )
  })
)
verify("Spark uses the player's refreshed 30-second condenser even without Witchgleam hits", () => {
  let result = run([
    line(100.0, condenser(40.0)),
    line(1200.0, condenser(30.0)),
    line(1300.0, condenser(~target=actor("10000002", "Other"), 40.0)),
    line(2200.0, cast("95EC")),
    pause(2400.0),
  ])
  partial(
    result.session.alerts,
    [{"messageKey": "electropePlayer", "values": {"dir": "W", "stacks": 0}}],
  )
})
verify("keeps available player-side guidance when the condenser observation is missing", () => {
  let result = run([line(1000.0, hit()), line(2000.0, cast("95EC")), pause(2200.0)])
  partial(
    result.session.alerts,
    [{"messageKey": "electropePlayer", "values": {"dir": "W", "mech": "unknown"}}],
  )
})
verify("reads the current stack count at the delayed Lightning Cage reminder", () => {
  let result = run([
    line(100.0, condenser(40.0)),
    pause(600.0),
    line(1000.0, cast("95CE")),
    line(2000.0, hit()),
    line(3500.0, hit()),
    pause(4000.0),
  ])
  partial(result.session.alerts, [{"messageKey": "condenserReminder", "values": {"stacks": 3}}])
})
verify("rejects a mine with absent coordinates", () => {
  insufficient(run([line(100.0, Raid.mine("40000010", None, Some(90.0), ()))]))
})
verify("discards a recycled mine's previous hits even when its new coordinates are absent", () => {
  let events = Raid.mines()
  let result = run(
    events
    ->Array.slice(~start=0, ~end=11)
    ->Array.concat([line(4500.0, Raid.mine("40000010", None, None, ()))])
    ->Array.concat(events->Array.slice(~start=11)),
  )
  equal(result.session.alerts, [])
})
verify("matches Korean mine and boss names literally", () => {
  let result = run(
    Raid.mines()->Array.map(((time, text)) => (
      time,
      text->Option.map(
        text =>
          text
          ->String.replaceAll("Electromine", "전기 지뢰")
          ->String.replaceAll("Wicked Thunder", "위키드 선더"),
      ),
    )),
  )
  partial(result.session.alerts, [{"messageKey": "electropeMine", "values": {"dir": "NW"}}])
})
verify("counts the long-debuff bonus once even when the status is repeated", () => {
  let result = run([
    line(100.0, condenser(40.0)),
    line(200.0, condenser(40.0)),
    pause(700.0),
    line(1000.0, hit()),
    line(2000.0, cast("95CE")),
    pause(5000.0),
  ])
  partial(result.session.alerts, [{"messageKey": "condenserReminder", "values": {"stacks": 2}}])
})
verify("clears the player phase and cancels expiry warnings on wipe", () => {
  let result = run([
    line(100.0, condenser(40.0)),
    pause(600.0),
    line(1000.0, hit()),
    line(2000.0, "Director 21:80034E6C:4000000F:4D0:00:00:00"),
    pause(33100.0),
    line(33200.0, "260 104:1:0:1:1"),
    line(33300.0, "260 104:1:1:1:1"),
    line(34000.0, cast("95C5")),
  ])
  equal(alerts(result, result.frames->Array.length - 4), [])
  partial(result.session.alerts, [{"messageKey": "electropeCardinals"}])
})

verify(
  "excludes a cleared teammate from the initial group and cancels removed personal reminders",
  () => {
    let result = run([
      line(100.0, condenser(40.0)),
      line(200.0, condenser(~target=actor("10000002", "Other"), 40.0)),
      line(
        300.0,
        "StatusRemove 1E:F9F:Effect:0.00:40000001:Wicked Thunder:10000002:Other:00:50000:50000",
      ),
      pause(600.0),
      line(2000.0, cast("95CE")),
      line(
        3000.0,
        "StatusRemove 1E:F9F:Effect:0.00:40000001:Wicked Thunder:10000001:Player:00:50000:50000",
      ),
      pause(5000.0),
      pause(33100.0),
    ])
    partial(result.alerts, [{"messageKey": "condenserLong", "values": {"same": ""}}])
    equal(result.alerts->Array.length, 1)
  },
)

verify("replaces both the pending group preview and the spread on a corrected duration", () => {
  let result = run([
    line(100.0, condenser(20.0)),
    line(200.0, condenser(40.0)),
    pause(700.0),
    pause(13100.0),
    pause(33200.0),
  ])
  partial(
    result.alerts,
    [
      {"messageKey": "condenserLong", "dueMs": 700.0},
      {"messageKey": "condenserSpread", "dueMs": 33200.0},
    ],
  )
})

verify("Witchgleam still warns before the spread when both are due together", () => {
  let result = run([
    line(100.0, condenser(40.0)),
    pause(600.0),
    line(30100.0, cast("95CE")),
    pause(33100.0),
  ])
  partial(
    result.alerts,
    [
      {"messageKey": "condenserLong", "dueMs": 600.0},
      {"messageKey": "condenserReminder", "dueMs": 33100.0},
      {"messageKey": "condenserSpread", "dueMs": 33100.0},
    ],
  )
})

verify("preserves Witchgleam hits across a refresh and counts the next hit at 1000ms", () => {
  let result = run([
    line(100.0, condenser(20.0)),
    line(1000.0, hit()),
    line(1200.0, condenser(40.0)),
    line(1999.0, hit()),
    line(2000.0, hit()),
    line(3000.0, cast("95CE")),
    pause(6000.0),
  ])
  partial(result.session.alerts, [{"messageKey": "condenserReminder", "values": {"stacks": 3}}])
})

verify("Spark can use a recorded condenser when player identity arrives after the gain", () => {
  let result = withInputs(
    Raid.raid,
    [
      zone(1.0, "4D0"),
      F.log(2.0, 100.0, condenser(40.0)),
      player(3.0, 900.0, Raid.player.id, Raid.player.name),
      F.log(4.0, 2000.0, cast("95EC")),
      tick(5.0, 2200.0),
    ],
    (),
  )
  partial(
    result.session.alerts,
    [{"messageKey": "electropePlayerLong", "values": {"dir": "W", "stacks": 1}}],
  )
})

verify("replacing an established player discards the previous condenser roster", () => {
  let other = actor("10000002", "Other")
  let result = withInputs(
    Raid.raid,
    [
      zone(1.0, "4D0"),
      player(2.0, 0.0, Raid.player.id, Raid.player.name),
      F.log(3.0, 100.0, condenser(~target=other, 40.0)),
      player(4.0, 900.0, other.id, other.name),
      F.log(5.0, 2000.0, cast("95EC")),
      tick(6.0, 2200.0),
    ],
    (),
  )
  equal(result.session.alerts, [])
})
