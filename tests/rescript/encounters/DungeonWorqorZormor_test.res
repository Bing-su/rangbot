open EncounterScenario

let registration = registration("dt-dungeon-worqor-zormor")
let enter = language => start(registration, "worqor-zormor", "4A9", language)
let verify = (title, run) => check("worqor-zormor", title, run)
let verifyAsync = (title, run) => checkAsync("worqor-zormor", title, run)

let ryoqor: Input.actor = {id: "40000001", name: "Ryoqor Terteh"}
let gurfurlur: Input.actor = {id: "40000003", name: "Gurfurlur"}
let mapEffect = location => `257 101:800375A9:00020001:${location}:00:0000`
let castAt = (actorId, actor, ability, x, y, heading) =>
  `StartsCasting 14:${actorId}:${actor}:${ability}:Action:E0000000::2.00:${Float.toString(
      x,
    )}:${Float.toString(y)}:0:${Float.toString(heading)}`
let tether = id =>
  `Tether 23:${id}:Rorrloh Teh:${ryoqor.id}:${ryoqor.name}:0000:0000:0110:0000:0000:0000`
[
  ("1188", "ryoqor/arena"),
  ("118D", "kahderyor/arena"),
  ("118E", "gurfurlur/opening"),
]->Array.forEach(((seal, phaseId)) =>
  verify(`recovers the sealed arena ${seal} and drops the old schedule on unseal`, () => {
    let run = enter(None)
    equal(
      observedPhase(run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)),
      Some(phaseId),
    )
    run.log(17000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.upcoming(), [])
  })
)

[
  ("1A", "fire-first", "towardFireThenSpread", 47900.0),
  ("1B", "water-first", "knockbackFromWest", 48800.0),
]->Array.forEach(((location, route, messageKey, duration)) =>
  verify(`selects the observed tile ${location} and joins both orders on Sledgehammer`, () => {
    let run = enter(None)
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:118E:F")->ignore
    let selected = run.log(20800.0, mapEffect(location))
    equal(observedPhase(selected), Some("gurfurlur/opening/tiles/" ++ route))
    run.log(20900.0, mapEffect(location))->ignore
    equal(run.tick(22799.0).alerts, [])
    partial(run.tick(22800.0).alerts, [{"messageKey": messageKey, "dueMs": 22800.0}])
    equal(run.tick(22900.0).alerts, [])
    run.log(49000.0, mapEffect(location == "1A" ? "1B" : "1A"))->ignore
    partial(
      run.tick(51000.0).alerts,
      [
        {
          "messageKey": location == "1A" ? "knockbackFromWest" : "towardFireThenSpread",
          "dueMs": 51000.0,
        },
      ],
    )
    let joinAt = 20800.0 +. duration
    equal(remaining(run, "/sledgehammer-x3-35050"), Some(joinAt +. 5000.0 -. 51000.0))
    let joined = run.log(joinAt, Input.action("8DDB", gurfurlur, None))
    equal(observedPhase(joined), Some("gurfurlur/arena"))
    partial(
      run.log(21000.0 +. duration, mapEffect("1A")).alerts,
      [{"messageKey": "fireKnockbackFromWest"}],
    )
  })
)

verify("recovers at Arcane Stomp without assuming a recurring Sledgehammer is the opening", () => {
  let run = enter(None)
  equal(running(run.log(1000.0, Input.action("8DDB", gurfurlur, None))), Some(false))
  equal(
    observedPhase(run.log(2000.0, Input.action("8DDF", gurfurlur, None))),
    Some("gurfurlur/arena"),
  )
  equal(remaining(run, "/enduring-glory-35507"), Some(34000.0))
  partial(run.log(3000.0, mapEffect("19")).alerts, [{"messageKey": "fireKnockbackFromEast"}])
})

verify("warns once per Arcane Stomp even when the second target arrives first", () => {
  let run = enter(None)
  let hit = (sequence, index, target) =>
    Input.action(
      "8DDF",
      gurfurlur,
      Some({
        actionSequence: sequence,
        targetIndex: index,
        targetCount: 2.0,
        target,
      }),
    )
  let first: Input.actor = {id: "10000011", name: "First Player"}
  let second: Input.actor = {id: "10000012", name: "Second Player"}
  partial(run.log(2000.0, hit("0012", 1.0, second)).alerts, [{"messageKey": "absorbOrbs"}])
  equal(run.log(2010.0, hit("0012", 0.0, first)).alerts, [])
  partial(run.log(30000.0, hit("0013", 0.0, first)).alerts, [{"messageKey": "absorbOrbs"}])
})

verify("keeps both original wind tile warning deadlines", () => {
  let run = enter(None)
  run.log(1000.0, mapEffect("1D"))->ignore
  equal(run.tick(4999.0).alerts, [])
  partial(run.tick(5000.0).alerts, [{"messageKey": "knockbackAndAoe", "dueMs": 5000.0}])
  equal(run.tick(21399.0).alerts, [])
  partial(run.tick(21400.0).alerts, [{"messageKey": "knockbackAndTornadoes", "dueMs": 21400.0}])
})

[("1A", 47900.0), ("1B", 48800.0)]->Array.forEach(((location, duration)) =>
  verify(
    `joins the ${location} route on schedule and corrects when the join signal arrives late`,
    () => {
      let run = enter(None)
      run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:118E:F")->ignore
      run.log(20800.0, mapEffect(location))->ignore
      let joinAt = 20800.0 +. duration
      equal(observedPhase(run.tick(joinAt)), Some("gurfurlur/arena"))
      equal(remaining(run, "/sledgehammer-x3-35050"), Some(5000.0))
      run.log(joinAt +. 1000.0, Input.action("8DDB", gurfurlur, None))->ignore
      equal(remaining(run, "/sledgehammer-x3-35050"), Some(5000.0))
    },
  )
)

["1A", "1B"]->Array.forEach(location =>
  verify(`corrects the ${location} route at Arcane Stomp after missing the join signal`, () => {
    let run = enter(None)
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:118E:F")->ignore
    run.log(20800.0, mapEffect(location))->ignore
    let recovered = run.log(85000.0, Input.action("8DDF", gurfurlur, None))
    equal(observedPhase(recovered), Some("gurfurlur/arena"))
    equal(remaining(run, "/enduring-glory-35507"), Some(34000.0))
  })
)

verifyAsync("uses the cardinal add positions and tethers for the first Cold Feat", async () => {
  let run = enter(None)
  run.log(16000.0, "SystemLogMessage 29:80000001:7DD:0:1188:0")->ignore
  run.log(20000.0, Input.cast("8DA9", ryoqor, None, None))->ignore
  run.log(
    20100.0,
    castAt("40000002", "Rorrloh Teh", "8DAE", -108.0, 109.0, Math.Constants.pi /. 2.0),
  )->ignore
  run.log(20200.0, castAt("40000003", "Rorrloh Teh", "8DAE", -98.0, 119.0, 0.0))->ignore
  run.log(20210.0, tether("40000002"))->ignore
  run.log(20220.0, tether("40000002"))->ignore
  run.log(20230.0, tether("40000003"))->ignore
  let call = run.log(22000.0, Input.cast("8DAA", ryoqor, None, None)).alerts->Array.get(0)
  partial(
    call->Option.getOrThrow,
    {
      "messageKey": "startEither",
      "durationMs": 9500.0,
      "values": {"first": "NE", "second": "SE"},
    },
  )
  let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
  equal(translated(i18n, "startEither", alertValues(call)), Some("북동 또는 남동쪽 시작"))
  equal(run.tick(31499.0).alerts, [])
  partial(
    run.tick(31500.0).alerts,
    [{"messageKey": "moveEither", "values": {"first": "SW", "second": "NW"}, "dueMs": 31500.0}],
  )
})

verify("uses a generic dodge and clears the previous reminder when the next wave starts", () => {
  let run = enter(None)
  run.log(1000.0, Input.cast("8DA9", ryoqor, None, None))->ignore
  run.log(1100.0, tether("40000002"))->ignore
  partial(
    run.log(1200.0, Input.cast("8DAA", ryoqor, None, None)).alerts,
    [{"messageKey": "avoidUntethered"}],
  )
  partial(run.tick(10700.0).alerts, [{"messageKey": "avoidRemaining", "dueMs": 10700.0}])
  run.log(11000.0, Input.cast("8DAA", ryoqor, None, None))->ignore
  run.log(11200.0, Input.cast("8DA9", ryoqor, None, None))->ignore
  equal(run.tick(20500.0).alerts, [])
})

[(2.0, "N", "S"), (3.0, "NW", "NE")]->Array.forEach(((round, first, second)) =>
  verify(`uses the distinct Cold Feat layout on round ${Float.toString(round)}`, () => {
    let run = enter(None)
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:1188:F")->ignore
    for roundIndex in 0 to Int.fromFloat(round) - 1 {
      let n = Int.toFloat(roundIndex)
      run.log(2000.0 +. n *. 1000.0, Input.cast("8DA9", ryoqor, None, None))->ignore
    }
    let casts =
      round == 2.0
        ? [
            castAt("40000010", "Qorrloh Teh", "8DAF", -118.0, 109.0, 0.0),
            castAt("40000011", "Qorrloh Teh", "8DAF", -98.0, 109.0, 0.0),
          ]
        : [
            castAt("40000010", "Qorrloh Teh", "8DAF", -118.0, 109.0, 0.0),
            castAt("40000011", "Qorrloh Teh", "8DAF", -98.0, 129.0, 0.0),
            castAt("40000012", "Qorrloh Teh", "8DAF", -118.0, 129.0, 0.0),
            castAt("40000013", "Rorrloh Teh", "8DAE", -108.0, 109.0, Math.Constants.pi /. 2.0),
            castAt("40000014", "Rorrloh Teh", "8DAE", -98.0, 119.0, 0.0),
            castAt("40000015", "Rorrloh Teh", "8DAE", -108.0, 129.0, -.Math.Constants.pi /. 2.0),
          ]
    casts->Array.forEachWithIndex(
      (cast, ordinal) => {
        let index = Int.toFloat(ordinal)
        run.log(5000.0 +. index, cast)->ignore
      },
    )
    ["40000010", "40000011"]
    ->Array.concat(round == 3.0 ? ["40000012"] : [])
    ->Array.forEach(
      id => {
        run.log(5100.0, tether(id))->ignore
      },
    )
    partial(
      run.log(5200.0, Input.cast("8DAA", ryoqor, None, None)).alerts,
      [{"messageKey": "startDirection", "values": {"first": first}}],
    )
    partial(
      run.tick(14700.0).alerts,
      [{"messageKey": "moveDirection", "values": {"first": second}}],
    )
  })
)

verify("a new opening resets Gurfurlur tiles and cancels both previous wind deadlines", () => {
  let run = enter(None)
  let opening = "SystemLogMessage 29:80000001:7DC:0:118E:F"
  run.log(100.0, opening)->ignore
  run.log(60000.0, Input.action("8DDB", gurfurlur, None))->ignore
  run.log(90000.0, mapEffect("1D"))->ignore
  run.log(91000.0, opening)->ignore
  equal(run.tick(94000.0).alerts, [])
  run.log(106000.0, "SystemLogMessage 29:80000001:7DD:0:118E:0")->ignore
  equal(run.tick(110400.0).alerts, [])
  equal(run.log(110800.0, mapEffect("1A")).alerts, [])
  partial(run.tick(112800.0).alerts, [{"messageKey": "towardFireThenSpread"}])
})

verify("the seal confirmation preserves an observed Crystalline Storm", () => {
  let run = enter(None)
  let boss: Input.actor = {id: "40000002", name: "Kahderyor"}
  let shot = Input.cast("8DBC", boss, None, None)
  run.log(1000.0, Input.cast("8DBE", boss, None, None))->ignore
  run.log(15000.0, "SystemLogMessage 29:80000001:7DD:0:118D:0")->ignore
  partial(run.log(16000.0, shot).alerts, [{"messageKey": "stackDonutsInLines"}])
  run.log(20000.0, "SystemLogMessage 29:80000001:7DC:0:118D:F")->ignore
  partial(run.log(21000.0, shot).alerts, [{"messageKey": "stackDonutsInHole"}])
})
