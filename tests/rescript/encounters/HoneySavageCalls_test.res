module F = LightHeavyweightFixture
open F

let raid = "r2s"
let verify = (title, run) => check(raid, title, run)
let queen = boss("Honey B. Lovely")
let player = actor("10000001", "Player")
let partner = actor("10000002", "Partner")
let cast = (id, ~name=queen.name, ()) => Input.cast(id, boss(name), None, None)
let hit = id => Input.action(id, queen, None)
let gain = (id, ~seconds=10.0, ~target=player, ()) =>
  Input.gain(id, queen, target, Some("00"), Some(seconds))
let marker = (id, ~target=player, ()) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
let line = (atMs, line) => (atMs, Some(line))
let pause = atMs => (atMs, None)
let run = events =>
  withInputs(
    raid,
    [zone(1.0, "4CC"), F.player(2.0, 0.0, player.id, player.name)]->Array.concat(
      scheduled(3, events),
    ),
    (),
  )
let keys = (result: Driver.driver) => result.session.alerts->Array.map(alert => alert.messageKey)
let only = events => run(events)->keys

[
  ("9183", "global.aoe", "info", 3000),
  ("9C24", "global.aoe", "info", 3000),
  ("9C25", "global.aoe", "info", 3000),
  ("9C26", "global.aoe", "info", 3000),
  ("918F", "global.aoe", "info", 3000),
  ("91AA", "global.bigAoe", "info", 3000),
  ("9B7D", "global.getOut", "alert", 3000),
  ("91AC", "centerstage", "info", 9000),
  ("91AD", "outerstage", "info", 9000),
]->Array.forEach(((id, messageKey, severity, durationMs)) =>
  verify("preserves " ++ id ++ " severity, duration and Korean source matching", () => {
    [queen.name, "허니 B. 러블리"]->Array.forEach(
      name => {
        let result = run([line(100.0, cast(id, ~name, ()))])
        partial(
          result.session.alerts,
          [
            {
              "messageKey": messageKey,
              "speechKey": messageKey,
              "severity": severity,
              "durationMs": durationMs,
            },
          ],
        )
      },
    )
    equal(only([line(100.0, cast(id, ~name="Honey BX Lovely", ()))]), [])
  })
)
[
  ("9185", "partners"),
  ("9B09", "partners"),
  ("9184", "spread"),
  ("9B08", "spread"),
]->Array.forEach(((storeId, stored)) =>
  verify("stores " ++ storeId ++ " and reads it at the delayed reminder and resolution", () => {
    [
      ("9186", "middle", "global.sides"),
      ("9B0C", "middle", "global.sides"),
      ("9187", "out", "getUnder"),
      ("9B0D", "out", "getUnder"),
    ]->Array.forEach(
      ((id, direction, initial)) => {
        let result = run([
          line(100.0, cast(id, ())),
          line(200.0, cast(storeId, ())),
          pause(1599.0),
          pause(1600.0),
          line(5000.0, hit(id)),
        ])
        partial(alerts(result, 2), [{"messageKey": initial, "severity": "alert"}])
        partial(alerts(result, 3), [{"messageKey": "stored." ++ stored, "severity": "info"}])
        equal(alerts(result, 4), [])
        partial(
          alerts(result, 5),
          [{"messageKey": "reminder." ++ direction ++ "." ++ stored, "severity": "info"}],
        )
        equal(keys(result), ["resolve." ++ direction ++ "." ++ stored])
        equal(result.session.contentFailures, [])
      },
    )
  })
)
[("9186", "middle"), ("9187", "out")]->Array.forEach(((id, direction)) =>
  verify("uses one generic followup without stored evidence for " ++ id, () => {
    let (first, second) = Input.twoTargetRows(id, queen, "0014")
    let result = run([line(100.0, second), line(110.0, first)])
    equal(
      alerts(result, 2)->Array.map(alert => alert.SessionFrame.messageKey),
      ["resolve." ++ direction ++ ".none"],
    )
    equal(keys(result), [])
  })
)
verify("delays the first heart call and suppresses later stacks in that beat", () => {
  let result = run([
    line(10.0, cast("9C24", ())),
    line(100.0, gain("F52", ())),
    line(1000.0, gain("F53", ())),
    pause(17099.0),
    pause(17100.0),
    pause(18000.0),
    line(18100.0, gain("F54", ())),
    pause(35100.0),
  ])
  equal(alerts(result, 5), [])
  partial(alerts(result, 6), [{"messageKey": "heart.one", "dueMs": 17100}])
  equal(alerts(result, 7), [])
  equal(alerts(result, 8), [])
  equal(keys(result), [])
})
verify(
  "recovers the second beat's state without consuming suppression on unknown heart stacks",
  () => {
    equal(
      only([
        line(100.0, gain("F52", ())),
        line(1000.0, hit("9C25")),
        line(1100.0, gain("F53", ())),
      ]),
      ["heart.oneStart"],
    )
    equal(only([line(10.0, cast("9C26", ())), line(100.0, gain("F53", ()))]), [])
  },
)
[("F52", "heart.zero"), ("F53", "heart.oneStart")]->Array.forEach(((effect, key)) =>
  verify("selects second-beat roles from " ++ effect, () => {
    let opening = line(10.0, cast("9C25", ()))
    equal(only([opening, line(100.0, gain(effect, ()))]), [key])
    equal(only([opening, line(100.0, gain(effect, ~target=partner, ()))]), [])
  })
)
verify("collects both tank markers and consumes the target list before the next call", () => {
  let result = run([
    line(100.0, marker("01D7", ~target=partner, ())),
    line(150.0, marker("01D7", ())),
    pause(200.0),
    line(6000.0, marker("01D7", ~target=partner, ())),
    pause(6100.0),
  ])
  partial(alerts(result, 4), [{"messageKey": "global.tankCleaveOnYou"}])
  equal(keys(result), ["avoidCleave"])
})
[(true, "avoidTowers"), (false, "global.getTowers")]->Array.forEach(((marked, expected)) =>
  verify(
    "uses the spread markers with the one-heart role (marked=" ++ Bool.toString(marked) ++ ")",
    () => {
      let target = marked ? player : partner
      let result = run([
        line(10.0, cast("9C25", ())),
        line(100.0, gain("F53", ())),
        line(200.0, marker("0203", ~target, ())),
        pause(300.0),
        line(1500.0, marker("0203", ~target=partner, ())),
        pause(1600.0),
      ])
      partial(alerts(result, 5), [{"messageKey": expected}])
      equal(keys(result), [])
    },
  )
)
verify("keeps puddles personal and suppresses paired stack markers", () => {
  equal(only([line(100.0, marker("00EA", ~target=partner, ()))]), [])
  equal(only([line(100.0, marker("00EA", ()))]), ["puddle"])
  let result = run([
    line(100.0, marker("0205", ())),
    line(101.0, marker("0205", ~target=partner, ())),
    line(1100.0, marker("0205", ())),
  ])
  equal(alerts(result, 3), [])
  equal(keys(result), ["stacks"])
  equal(only([line(100.0, marker("0103", ()))]), ["global.sharedTankBusterOnYou"])
})
[
  (26.0, "defamationOnYou", "avoidDefamations", 46100.0),
  (46.0, "avoidDefamations", "defamationOnYou", 26100.0),
]->Array.forEach(((seconds, first, second, towerAt)) =>
  verify(
    "schedules both poison groups and the opposite tower for " ++
    Float.toString(seconds) ++ " seconds",
    () => {
      let opposite = seconds == 26.0 ? 46.0 : 26.0
      let result = run([
        line(100.0, gain("F5E", ~seconds, ())),
        line(110.0, gain("F5E", ~seconds=opposite, ~target=partner, ())),
        pause(20100.0),
        pause(26100.0),
        pause(40100.0),
        pause(46100.0),
      ])
      partial(alerts(result, 4), [{"messageKey": first, "durationMs": 6000}])
      partial(alerts(result, 6), [{"messageKey": second, "durationMs": 6000}])
      partial(
        result.alerts->Array.filter(alert => alert.messageKey == "global.getTowers"),
        [{"dueMs": towerAt}],
      )
    },
  )
)
verify("opens a new pair of explosion timers at the poison suppression boundary", () => {
  let otherPoison = gain("F5E", ~seconds=26.0, ~target=partner, ())
  let result = run([
    line(100.0, otherPoison),
    line(46099.0, otherPoison),
    line(46100.0, otherPoison),
    pause(86100.0),
  ])
  equal(result.alerts->Array.map(alert => alert.dueMs), [20100.0, 40100.0, 66100.0, 86100.0])
})

verify("uses generic defamations when only another player's poison is known", () =>
  equal(
    only([line(100.0, gain("F5E", ~seconds=26.0, ~target=partner, ())), pause(20100.0)]),
    ["defamations"],
  )
)
[12.0, 28.0, 44.0, 62.0]->Array.forEach(seconds =>
  verify(
    "pairs alpha and beta by the " ++
    Float.toString(seconds) ++ "-second duration after all observations arrive",
    () => {
      let result = run([
        line(100.0, gain("F5C", ~seconds, ())),
        line(200.0, gain("F5D", ~seconds, ~target=partner, ())),
        pause(seconds *. 1000.0 -. 9900.0),
      ])
      partial(
        result.session.alerts,
        [{"messageKey": "mergePlayer", "values": {"player": "Partner"}}],
      )
      equal(result.session.alerts->Array.length, 1)
    },
  )
)
verify("identifies the beta player by ID and does not emit the spectator merge", () => {
  let result = run([
    line(100.0, gain("F5C", ~seconds=12.0, ~target=partner, ())),
    line(100.0, gain("F5D", ~seconds=12.0, ())),
    pause(2100.0),
  ])
  partial(result.session.alerts, [{"messageKey": "mergePlayer", "values": {"player": "Partner"}}])
  equal(result.session.alerts->Array.length, 1)
})
verify("announces other pairs and keeps missing partners explicit", () => {
  let result = run([
    line(100.0, gain("F5C", ~seconds=12.0, ~target=partner, ())),
    line(100.0, gain("F5D", ~seconds=12.0, ~target=actor("10000003", "Player"), ())),
    pause(2100.0),
  ])
  partial(
    result.session.alerts,
    [{"messageKey": "mergeOthers", "values": {"alpha": "Partner", "beta": "Player"}}],
  )
  let missing = run([line(100.0, gain("F5C", ~seconds=12.0, ())), pause(2100.0)])
  partial(missing.session.alerts, [{"messageKey": "mergePlayer", "values": {"player": "???"}}])
})
verify("keeps all four merge deadlines when the eight debuffs arrive together", () => {
  let events = [12.0, 28.0, 44.0, 62.0]->Array.flatMapWithIndex((seconds, index) => {
    let index = Int.toString(index)
    [
      line(100.0, gain("F5C", ~seconds, ~target=actor("1000001" ++ index, "Alpha " ++ index), ())),
      line(100.0, gain("F5D", ~seconds, ~target=actor("1000002" ++ index, "Beta " ++ index), ())),
    ]
  })
  let result = run(events->Array.concat([2100.0, 18100.0, 34100.0, 52100.0]->Array.map(pause)))
  let merges = result.alerts->Array.filter(alert => alert.messageKey == "mergeOthers")
  equal(
    merges->Array.map(alert => (alert.dueMs, alert.values)),
    [
      (2100.0, {"alpha": "Alpha 0", "beta": "Beta 0"}),
      (18100.0, {"alpha": "Alpha 1", "beta": "Beta 1"}),
      (34100.0, {"alpha": "Alpha 2", "beta": "Beta 2"}),
      (52100.0, {"alpha": "Alpha 3", "beta": "Beta 3"}),
    ],
  )
})
verify("cancels delayed calls and clears stored mechanics on a wipe", () => {
  let result = run([
    line(10.0, cast("9185", ())),
    line(100.0, cast("9186", ())),
    line(200.0, gain("F5E", ~seconds=26.0, ())),
    line(300.0, "Director 21:80034E6C:4000000F:4CC:00:00:00"),
    pause(50000.0),
    line(51000.0, hit("9186")),
  ])
  equal(alerts(result, 6), [])
  equal(keys(result), ["resolve.middle.none"])
})

let lose = (effect, target: Input.actor) =>
  `StatusRemove 1E:${effect}:Effect:0.00:40000001:Honey B. Lovely:${target.id}:${target.name}:00:50000:50000`

[("F5C", "F5D"), ("F5D", "F5C")]->Array.forEach(((mine, theirs)) => {
  verify(`does not name a removed ${theirs} partner`, () => {
    let result = run([
      line(100.0, gain(mine, ~seconds=12.0, ())),
      line(200.0, gain(theirs, ~seconds=12.0, ~target=partner, ())),
      line(300.0, lose(theirs, partner)),
      pause(2200.0),
    ])
    partial(result.alerts, [{"messageKey": "mergePlayer", "values": {"player": "???"}}])
  })
  verify(`does not announce a resolved personal ${mine} pair as a spectator`, () => {
    equal(
      only([
        line(100.0, gain(mine, ~seconds=12.0, ())),
        line(200.0, gain(theirs, ~seconds=12.0, ~target=partner, ())),
        line(300.0, lose(mine, player)),
        pause(2200.0),
      ]),
      [],
    )
  })
})

verify("moves a refreshed venom to its new deadline without retaining the old partner", () => {
  let result = run([
    line(100.0, gain("F5C", ~seconds=12.0, ())),
    line(200.0, gain("F5D", ~seconds=12.0, ~target=partner, ())),
    line(300.0, gain("F5C", ~seconds=28.0, ())),
    pause(2100.0),
    pause(18300.0),
  ])
  partial(
    result.alerts,
    [{"messageKey": "mergePlayer", "dueMs": 18300.0, "values": {"player": "???"}}],
  )
  equal(result.alerts->Array.length, 1)
})

verify("keeps the tower after the short poison has resolved", () => {
  let result = run([
    line(100.0, gain("F5E", ~seconds=26.0, ())),
    line(26100.0, lose("F5E", player)),
    pause(40100.0),
    pause(46100.0),
  ])
  partial(result.session.alerts, [{"messageKey": "global.getTowers", "dueMs": 46100.0}])
})

verify("keeps an unrecognized duration personal without inferring a partner", () => {
  let result = run([
    line(100.0, gain("F5C", ~seconds=15.0, ())),
    line(200.0, gain("F5D", ~seconds=15.0, ~target=partner, ())),
    pause(5100.0),
  ])
  partial(result.alerts, [{"messageKey": "mergePlayer", "values": {"player": "???"}}])
})

verify("does not keep a moved beta in the old spectator pair", () => {
  let result = run([
    line(100.0, gain("F5C", ~seconds=12.0, ~target=partner, ())),
    line(200.0, gain("F5D", ~seconds=12.0, ~target=actor("10000003", "Beta"), ())),
    line(300.0, gain("F5D", ~seconds=28.0, ~target=actor("10000003", "Beta"), ())),
    pause(2100.0),
  ])
  partial(
    result.alerts,
    [{"messageKey": "mergeOthers", "values": {"alpha": "Partner", "beta": "???"}}],
  )
})

verify("replaces the previous alpha for a slot without a duplicate spectator warning", () => {
  let result = run([
    line(100.0, gain("F5C", ~seconds=12.0, ~target=partner, ())),
    line(200.0, gain("F5C", ~seconds=12.0, ~target=actor("10000003", "New"), ())),
    pause(2200.0),
  ])
  partial(
    result.alerts,
    [{"messageKey": "mergeOthers", "dueMs": 2200.0, "values": {"alpha": "New", "beta": "???"}}],
  )
})

verify("keeps party poison deadlines and only the corrected personal tower", () => {
  let result = run([
    line(100.0, gain("F5E", ~seconds=26.0, ~target=partner, ())),
    line(200.0, gain("F5E", ~seconds=26.0, ())),
    line(1300.0, gain("F5E", ~seconds=46.0, ())),
    line(1500.0, gain("F5E", ~seconds=46.0, ())),
    pause(47000.0),
  ])
  partial(
    result.alerts,
    [
      {"messageKey": "avoidDefamations", "dueMs": 20100.0},
      {"messageKey": "global.getTowers", "dueMs": 27300.0},
      {"messageKey": "defamationOnYou", "dueMs": 40100.0},
    ],
  )
})

verify("late personal markers cannot enter the next tank or spread group", () => {
  let result = run([
    line(100.0, marker("01D7", ~target=partner, ())),
    pause(200.0),
    line(250.0, marker("01D7", ())),
    line(6000.0, marker("01D7", ~target=partner, ())),
    pause(6100.0),
    line(7000.0, marker("0203", ~target=partner, ())),
    pause(7100.0),
    line(7150.0, marker("0203", ())),
    line(8500.0, marker("0203", ~target=partner, ())),
    pause(8600.0),
  ])
  partial(alerts(result, 6), [{"messageKey": "avoidCleave"}])
  equal(keys(result), [])
})

[("9186", "middle"), ("9187", "out")]->Array.forEach(((id, direction)) =>
  verify("reads the latest assignment again at execution for " ++ id, () => {
    let result = run([
      line(100.0, cast("9184", ())),
      line(200.0, cast(id, ())),
      pause(1700.0),
      line(2000.0, cast("9185", ())),
      line(5000.0, hit(id)),
    ])
    partial(
      alerts(result, 4),
      [{"messageKey": "reminder." ++ direction ++ ".spread", "dueMs": 1700.0}],
    )
    equal(keys(result), ["resolve." ++ direction ++ ".partners"])
  })
)

verify(
  "overlapping reminders read independently and hits leave the latest assignment intact",
  () => {
    let result = run([
      line(100.0, cast("9184", ())),
      line(200.0, cast("9186", ())),
      line(300.0, cast("9B0C", ())),
      line(400.0, cast("9187", ())),
      pause(1700.0),
      line(1750.0, cast("9B09", ())),
      pause(1800.0),
      pause(1900.0),
      line(2000.0, hit("9186")),
      line(2100.0, hit("9187")),
    ])
    partial(alerts(result, 6), [{"messageKey": "reminder.middle.spread", "dueMs": 1700.0}])
    partial(alerts(result, 8), [{"messageKey": "reminder.middle.partners", "dueMs": 1800.0}])
    partial(alerts(result, 9), [{"messageKey": "reminder.out.partners", "dueMs": 1900.0}])
    partial(alerts(result, 10), [{"messageKey": "resolve.middle.partners"}])
    equal(keys(result), ["resolve.out.partners"])
    equal(result.session.contentFailures, [])
  },
)

verify(
  "accepts the first laser target without carrying a suppressed row into the next wave",
  () => {
    let result = run([
      line(100.0, marker("01D7", ())),
      pause(200.0),
      line(5099.0, marker("01D7", ())),
      line(5100.0, marker("01D7", ~target=partner, ())),
      pause(5200.0),
    ])
    partial(alerts(result, 3), [{"messageKey": "global.tankCleaveOnYou"}])
    equal(keys(result), ["avoidCleave"])
  },
)

verify("a new Beat cancels a pending spread without marking the next wave", () => {
  let result = run([
    line(100.0, marker("0203", ())),
    line(150.0, cast("9C25", ())),
    pause(200.0),
    line(300.0, gain("F53", ())),
    line(1100.0, marker("0203", ~target=partner, ())),
    pause(1200.0),
  ])
  equal(alerts(result, 4), [])
  equal(keys(result), ["global.getTowers"])
})

// Beat progression currently matches by ability alone. The raidwide also checks the source name.
[
  ("advance", cast("9C25", ()), true, true),
  ("duplicate", cast("9C24", ()), true, false),
  ("renamed", cast("9C25", ~name="Other", ()), false, true),
  ("foreign", Input.cast("9C25", actor("40000009", "Other"), None, None), false, true),
  ("foreign execution", Input.action("9C25", actor("40000009", "Other"), None), false, true),
  ("unrelated", Input.cast("AABB", actor("40000009", "Other"), None, None), false, false),
  ("recovery", hit("9C25"), false, true),
]->Array.forEach(((label, event, raidwide, cancel)) =>
  verify("Beat with pending spread and heart: " ++ label, () => {
    let result = run([
      line(10.0, cast("9C24", ())),
      line(100.0, gain("F53", ())),
      line(200.0, marker("0203", ())),
      line(250.0, event),
      pause(300.0),
      pause(17100.0),
    ])
    let messages = i => alerts(result, i)->Array.map(alert => alert.SessionFrame.messageKey)
    equal(messages(5), raidwide ? ["global.aoe"] : [])
    equal(messages(6), cancel ? [] : ["avoidTowers"])
    equal(keys(result), cancel ? [] : ["heart.one"])
    equal(result.session.contentFailures, [])
  })
)
