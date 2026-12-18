module F = LightHeavyweightFixture
open F
module Property = LogTest.Check
let log = F.log

let raid = "r1n"
let verify = (title, run) => check(raid, title, run)
let cat = "Black Cat"
let cast = (sequence, atMs, id, ~source=cat, ~target=?, ()) =>
  F.cast(sequence, atMs, id, boss(source), target, None)
let position = (sequence, atMs, x, ~y=105.0, ~id="40000001", ()) =>
  log(
    sequence,
    atMs,
    "271 10F:" ++ id ++ ":0:00:00:" ++ Float.toString(x) ++ ":" ++ Float.toString(y) ++ ":0",
  )
let heading = (sequence, atMs, angle) =>
  log(sequence, atMs, "263 107:40000001:9311:100:100:0:" ++ Float.toString(angle))
let run = inputs => withInputs(raid, [zone(1.0, "4C9")]->Array.concat(inputs), ())
let output = inputs => run(inputs).session.alerts
let identified = player(2.0, 0.0, "10FF0001", "Player")
let playerTarget = actor("10FF0001", "Player")
let otherTarget = actor("10FF0002", "Other Player")
let pi = CompassGeometry.pi

[
  ("9309", "global.leftThenRight", "alert", 9500),
  ("930C", "global.rightThenLeft", "alert", 9500),
  ("9340", "global.aoe", "info", 3000),
  ("931D", "global.knockback", "alert", 3000),
  ("931F", "leapingWestWestEast", "info", 10500),
  ("9320", "leapingWestEastWest", "info", 10500),
  ("9321", "leapingEastWestEast", "info", 10500),
  ("9322", "leapingEastEastWest", "info", 10500),
]->Array.forEach(((ability, messageKey, severity, durationMs)) =>
  verify("ports " ++ ability ++ " in both log languages", () => {
    ["Black Cat", "블랙 캣"]->Array.forEach(
      source =>
        partial(
          output([cast(2.0, 100.0, ability, ~source, ())]),
          [
            {
              "messageKey": messageKey,
              "severity": severity,
              "durationMs": durationMs,
              "speechKey": messageKey,
            },
          ],
        ),
    )
    equal(output([cast(2.0, 100.0, ability, ~source="Other", ())]), [])
  })
)
["Black Cat", "Copy Cat", "블랙 캣", "카피 캣"]->Array.forEach(source =>
  verify("calls Elevate only for the identified local target (" ++ source ++ ")", () => {
    partial(
      output([identified, cast(3.0, 100.0, "9317", ~source, ~target=playerTarget, ())]),
      [{"messageKey": "uncrackedTile", "severity": "info"}],
    )
    equal(output([cast(2.0, 100.0, "9317", ~source, ~target=playerTarget, ())]), [])
    equal(output([identified, cast(3.0, 100.0, "9317", ~source, ~target=otherTarget, ())]), [])
  })
)
["934A", "933C", "9319"]->Array.forEach(ability =>
  verify("preserves targeted response branches for " ++ ability, () => {
    let prefix = ability == "934A" ? "global.tankBuster" : "global.stack"
    let self = output([identified, cast(3.0, 100.0, ability, ~target=playerTarget, ())])
    let other = output([identified, cast(3.0, 100.0, ability, ~target=otherTarget, ())])
    partial(self, [{"messageKey": prefix ++ "OnYou", "severity": "alert"}])
    partial(
      other,
      [
        {
          "messageKey": prefix ++ "OnPlayer",
          "severity": ability == "934A" ? "info" : "alert",
          "values": {"player": "Other Player"},
        },
      ],
    )
  })
)
[("19", "alert"), ("24", "alert"), ("20", "info")]->Array.forEach(((job, severity)) =>
  verify("uses job " ++ job ++ " for an untargeted tankbuster", () => {
    let stats = log(
      3.0,
      0.0,
      `PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6`,
    )
    let expected = [{"messageKey": "global.tankBuster", "severity": severity}]
    partial(output([identified, stats, cast(4.0, 100.0, "934A", ())]), expected)
    partial(output([identified, stats, cast(4.0, 100.0, "934A", ~target=boss(cat), ())]), expected)
  })
)
verify("keeps generic warnings when target or role evidence is unavailable", () => {
  partial(
    output([cast(2.0, 100.0, "934A", ())]),
    [{"messageKey": "global.tankBuster", "severity": "info"}],
  )
  partial(
    output([cast(2.0, 100.0, "933C", ())]),
    [{"messageKey": "global.stackMarker", "severity": "alert"}],
  )
})
[(95.0, "mouserStay"), (105.0, "mouserReturn")]->Array.forEach(((x, messageKey)) =>
  verify("reads tile " ++ Float.toString(x) ++ " at the 200 ms deadline", () => {
    let result = run([
      cast(2.0, 100.0, "996B", ()),
      position(3.0, 299.0, x, ()),
      tick(4.0, 299.0),
      tick(5.0, 300.0),
    ])
    equal(alerts(result, 3), [])
    partial(
      result.session.alerts,
      [{"messageKey": messageKey, "dueMs": 300, "severity": "info", "durationMs": 11000}],
    )
    partial(
      output([position(2.0, 1.0, x, ()), cast(3.0, 100.0, "996B", ()), tick(4.0, 300.0)]),
      [{"messageKey": messageKey}],
    )
  })
)
[
  (94.0, 105.0),
  (96.0, 105.0),
  (95.0, 104.0),
  (95.0, 106.0),
  (100.0, 105.0),
  (85.0, 115.0),
]->Array.forEach(((x, y)) =>
  verify(
    "rejects a tile outside the strict tolerance (" ++
    Float.toString(x) ++
    "," ++
    Float.toString(y) ++ ")",
    () => {
      let current = run([
        position(2.0, 1.0, x, ~y, ()),
        cast(3.0, 100.0, "996B", ()),
        tick(4.0, 300.0),
      ]).session
      equal(current.alerts, [])
      partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
    },
  )
)
verify("does not use another actor's position or retain a previous matched tile", () => {
  equal(
    output([
      position(2.0, 1.0, 95.0, ~id="40000002", ()),
      cast(3.0, 100.0, "996B", ()),
      tick(4.0, 300.0),
    ]),
    [],
  )
  equal(
    output([
      position(2.0, 1.0, 95.0, ()),
      cast(3.0, 100.0, "996B", ()),
      tick(4.0, 300.0),
      position(5.0, 400.0, 100.0, ()),
      cast(6.0, 500.0, "996B", ()),
      tick(7.0, 700.0),
    ]),
    [],
  )
  equal(
    output([
      position(2.0, 1.0, 95.0, ~id="10000001", ()),
      F.cast(3.0, 100.0, "996B", actor("10000001", "Player"), None, None),
      tick(4.0, 300.0),
    ]),
    [],
  )
})
[
  "261 105:Remove:40000001",
  "261 105:Add:40000001:BNpcID:1",
  "RemoveCombatant 04:40000001:Black Cat:0:64:0000:0::0:0:1:1:0:0:0:0:95:105:0:0",
  "AddCombatant 03:40000001:Black Cat:0:64:0000:0::0:0:1:1:0:0:0:0:95:105:0:0",
]->Array.forEach(change =>
  verify("does not reuse a former actor's Mouser tile after " ++ change, () => {
    let result = run([
      position(2.0, 1.0, 95.0, ()),
      cast(3.0, 100.0, "996B", ()),
      log(4.0, 150.0, change),
      tick(5.0, 300.0),
    ])
    equal(result.session.alerts, [])
    result.next(cast(6.0, 350.0, "996B", ()))->ignore
    equal(result.tick(550.0).alerts, [])
    result.next(position(8.0, 600.0, 105.0, ()))->ignore
    result.next(cast(9.0, 700.0, "996B", ()))->ignore
    partial(result.tick(900.0).alerts, [{"messageKey": "mouserReturn", "dueMs": 900}])
    equal(result.failures, [])
  })
)
verify("retains the teleport tile rather than replacing it with a later movement sample", () => {
  let result = run([
    position(2.0, 1.0, 95.0, ()),
    cast(3.0, 100.0, "996B", ()),
    log(4.0, 150.0, "270 10E:40000001:0:0002:0014:100:100:0"),
    log(5.0, 160.0, "261 105:Change:40000001:PosX:105:PosY:105:PosZ:0:Heading:0"),
    tick(6.0, 300.0),
  ])
  partial(result.session.alerts, [{"messageKey": "mouserStay", "dueMs": 300, "durationMs": 11000}])
  equal(result.failures, [])
})
verify("does not let a cancelled cast consume a replacement actor's newly observed tile", () => {
  let result = run([
    position(2.0, 1.0, 95.0, ()),
    cast(3.0, 100.0, "996B", ()),
    cast(4.0, 110.0, "996B", ()),
    log(5.0, 150.0, "261 105:Remove:40000001"),
    position(6.0, 200.0, 105.0, ()),
    tick(7.0, 310.0),
  ])
  equal(result.alerts, [])
  equal(result.session.logRuleTasks, [])
  result.next(cast(8.0, 400.0, "996B", ()))->ignore
  partial(result.tick(600.0).alerts, [{"messageKey": "mouserReturn", "dueMs": 600}])
  equal(result.failures, [])
})
verify("cancels only the removed actor's work within the shared Mouser group", () => {
  let result = run([
    position(2.0, 1.0, 95.0, ()),
    position(3.0, 2.0, 105.0, ~id="40000002", ()),
    cast(4.0, 100.0, "996B", ()),
    F.cast(5.0, 110.0, "996B", actor("40000002", "Copy Cat"), None, None),
    log(6.0, 150.0, "261 105:Remove:40000001"),
    tick(7.0, 310.0),
  ])
  partial(result.alerts, [{"messageKey": "mouserReturn", "dueMs": 310}])
  equal(result.session.logRuleTasks, [])
  equal(result.failures, [])
})
[
  (0.0, "intercardsCards"),
  (pi /. 2.0, "intercardsCards"),
  (pi, "intercardsCards"),
  (-.pi /. 2.0, "intercardsCards"),
  (pi /. 4.0, "cardsIntercards"),
  (-.pi /. 4.0, "cardsIntercards"),
  (3.0 *. pi /. 4.0, "cardsIntercards"),
  (-3.0 *. pi /. 4.0, "cardsIntercards"),
]->Array.forEach(((center, messageKey)) =>
  verify(
    "keeps heading sector " ++
    Float.toString(center) ++ " across full rotations and offsets within the sector",
    () => {
      let property = Property.twoArguments(
        Property.integer({"min": -3.0, "max": 3.0}),
        Property.integer({"min": -3926.0, "max": 3926.0}),
        (turns, offset) => {
          // The exact 22.5-degree boundary is covered by the following regression.
          let angle = center +. turns *. 2.0 *. pi +. offset /. 10_000.0
          partial(output([heading(2.0, 100.0, angle)]), [{"messageKey": messageKey}])
        },
      )
      Property.verify(property, {"numRuns": 25, "examples": [(0.0, 0.0), (1.0, 0.0)]})
    },
  )
)
verify("rounds crossing sectors and suppresses duplicates for exactly five seconds", () => {
  partial(output([heading(2.0, 100.0, pi /. 8.0 -. 0.0001)]), [{"messageKey": "intercardsCards"}])
  partial(output([heading(2.0, 100.0, pi /. 8.0 +. 0.0001)]), [{"messageKey": "cardsIntercards"}])
  let run = run([
    heading(2.0, 100.0, 0.0),
    heading(3.0, 5099.0, pi /. 4.0),
    heading(4.0, 5100.0, pi /. 4.0),
  ])
  equal(alerts(run, 2), [])
  partial(alerts(run, 3), [{"messageKey": "cardsIntercards"}])
})
["wipe", "reset", "sourceLost", "zone"]->Array.forEach(kind =>
  verify("clears delayed Mouser work and observations on " ++ kind, () => {
    let invalidation = switch kind {
    | "wipe" => log(4.0, 150.0, "Director 21:80034E6C:4000000F:B5D:00:00:00")
    | "zone" => log(4.0, 150.0, "Territory 01:123:Other")
    | kind => Driver.wire({"kind": kind, "sequence": 4, "elapsedMs": 150})
    }
    let current = run([
      position(2.0, 1.0, 95.0, ()),
      cast(3.0, 100.0, "996B", ()),
      invalidation,
      tick(5.0, 300.0),
    ]).session
    equal(current.alerts, [])
    equal(current.sharedState, Some(Dict.make()))
  })
)
checkAsync(
  raid,
  "localizes nested global directions independently of log and UI language",
  async () => {
    let instance = await ContentRuntime.createI18n("en", entry(raid).catalogs)
    equal(translated(instance, "ko", "mouserStay"), Some("남서  =>  남동 (그대로)"))
    equal(translated(instance, "ko", "mouserReturn"), Some("남서 => 남동 => 남서"))
    equal(translated(instance, "en", "mouserReturn"), Some("SW => SE => SW"))
    equal(translated(instance, "ko", "uncrackedTile"), Some("부서지지 않은 칸으로 유도"))
  },
)
