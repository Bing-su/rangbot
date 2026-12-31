open EncounterTimelineScenario
let entry = registration("dt-raid-r6s")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "Sugar Riot"}
let player: Input.actor = {id: "10FF0001", name: "Player"}
let cast = id => Input.cast(id, boss, None, None)
let effect = (flags, location) => `257 101:800375A9:${flags}:${location}:00:0000`
let tether = (id, source) =>
  `Tether 23:${source}:Drawing:${Driver.text(boss.id)}:${Driver.text(
      boss.name,
    )}:0000:0000:${id}:10029769:000F:0000`
let driver = (~job=24.0, ()) => {
  let run = createDriver(registration, "r6s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EB"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run
}
[
  (19.0, "1163", "A691", "blue.in"),
  (19.0, "1164", "A691", "red.out"),
  (24.0, "1163", "A692", "avoidCleave"),
]->Array.forEach(((job, tint, id, messageKey)) =>
  check("r6s", `selects Color Riot by job ${Driver.text(job)}, tint ${tint} and cast ${id}`, () => {
    let run = driver(~job, ())
    run.log(100.0, Input.gain(tint, boss, player, None, None))->ignore
    partial(run.log(200.0, cast(id)).alerts, [{"messageKey": messageKey, "dueMs": 200.0}])
  })
)

check("r6s", "remembers Color Clash and warns eighteen seconds after receipt", () => {
  let run = driver()
  partial(run.log(100.0, cast("A68D")).alerts, [{"messageKey": "storedPartners"}])
  equal(run.tick(18099.0).alerts, [])
  partial(run.tick(18100.0).alerts, [{"messageKey": "global.stackWithPartner", "dueMs": 18100.0}])
})

check("r6s", "does not assign Color Riot to an unknown role", () => {
  let run = driver(~job=0.0, ())
  run.log(100.0, Input.gain("1163", boss, player, None, None))->ignore
  let frame = run.log(200.0, cast("A691"))
  equal(frame.alerts, [])
  equal(frame.ruleTrace->Array.some(({reason}) => reason == "insufficientEvidence"), true)
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 300.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 19.0,
    }),
  )->ignore
  partial(run.log(400.0, cast("A691")).alerts, [{"messageKey": "blue.in", "dueMs": 400.0}])
})

check("r6s", "keeps generic tank advice when the tint is missing", () => {
  let run = driver(~job=19.0, ())
  partial(
    run.log(100.0, cast("A691")).alerts,
    [{"messageKey": "global.tankCleaveOnYou", "dueMs": 100.0}],
  )
})

[19.0, 24.0]->Array.forEach(job =>
  check("r6s", `keeps Heating Up identity and expiry timing for job ${Driver.text(job)}`, () => {
    let run = driver(~job, ())
    let other = {...player, id: "10FF0002"}
    equal(run.log(100.0, Input.gain("1166", boss, other, Some("00"), Some(20.0))).alerts, [])
    partial(
      run.log(200.0, Input.gain("1166", boss, player, Some("00"), Some(20.0))).alerts,
      job == 24.0 ? [] : [{"messageKey": "defamationLater", "dueMs": 200.0, "severity": "info"}],
    )
    equal(run.tick(15199.0).alerts, [])
    partial(
      run.tick(15200.0).alerts,
      [{"messageKey": "defamation", "dueMs": 15200.0, "severity": "alert", "countdownMs": 5000.0}],
    )
    run.log(16000.0, Input.gain("1166", boss, player, Some("00"), Some(20.0)))->ignore
    run.log(17000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
    equal(run.tick(31000.0).alerts, [])
  })
)

[true, false]->Array.forEach(complete =>
  check(
    "r6s",
    `resolves Double Style only with both actor positions: ${Driver.text(complete)}`,
    () => {
      let run = driver()
      run.log(100.0, cast("93CA"))->ignore
      run.log(200.0, "271 10F:40000010:0:00:00:100:85:0")->ignore
      if complete {
        run.log(300.0, "271 10F:40000011:0:00:00:85:100:0")->ignore
      }
      equal(run.log(400.0, tether("013F", "40000010")).alerts, [])
      let frame = run.log(500.0, tether("0140", "40000011"))
      partial(
        frame.alerts,
        complete ? [{"messageKey": "launch", "values": {"start": "SW", "safe": "NE"}}] : [],
      )
      equal(frame.ruleTrace->Array.some(({reason}) => reason == "insufficientEvidence"), !complete)
      equal(run.log(600.0, tether("0140", "40000012")).alerts, [])
    },
  )
)

check(
  "r6s",
  "retains Double Style placements beyond thirty seconds and through ordinary movement",
  () => {
    let run = driver()
    run.log(100.0, "271 10F:40000010:0:00:00:100:85:0")->ignore
    run.log(200.0, "271 10F:40000011:0:00:00:85:100:0")->ignore
    run.log(300.0, "270 10E:40000010:0:0002:0014:100:115:0")->ignore
    run.log(400.0, "261 105:Change:40000011:PosX:115:PosY:100:PosZ:0:Heading:0")->ignore
    run.log(31000.0, cast("93CA"))->ignore
    run.log(31100.0, tether("013F", "40000010"))->ignore
    partial(
      run.log(31200.0, tether("0140", "40000011")).alerts,
      [{"messageKey": "launch", "dueMs": 31200.0, "values": {"start": "SW", "safe": "NE"}}],
    )
  },
)

[
  "261 105:Remove:40000010",
  "261 105:Add:40000010:BNpcID:1",
  "RemoveCombatant 04:40000010:Drawing:0:64:0000:0::0:0:1:1:0:0:0:0:100:85:0:0",
  "AddCombatant 03:40000010:Drawing:0:64:0000:0::0:0:1:1:0:0:0:0:100:85:0:0",
]->Array.forEach(change =>
  check("r6s", `clears placement and a collected tether after ${change}`, () => {
    let run = driver()
    run.log(100.0, cast("93CA"))->ignore
    run.log(200.0, "271 10F:40000010:0:00:00:100:85:0")->ignore
    run.log(300.0, "271 10F:40000011:0:00:00:85:100:0")->ignore
    run.log(400.0, tether("013F", "40000010"))->ignore
    run.log(500.0, change)->ignore
    equal(run.log(600.0, tether("0140", "40000011")).alerts, [])
    let missing = run.log(700.0, tether("013F", "40000010"))
    equal(missing.alerts, [])
    equal(missing.ruleTrace->Array.some(({reason}) => reason == "insufficientEvidence"), true)
    run.log(800.0, "271 10F:40000010:0:00:00:100:85:0")->ignore
    run.log(900.0, cast("93CA"))->ignore
    run.log(1000.0, tether("013F", "40000010"))->ignore
    partial(
      run.log(1100.0, tether("0140", "40000011")).alerts,
      [{"messageKey": "launch", "values": {"safe": "NE"}}],
    )
  })
)

check("r6s", "invalidates an older placement when a new teleport has no bearing", () => {
  let run = driver()
  run.log(100.0, cast("93CA"))->ignore
  run.log(200.0, "271 10F:40000010:0:00:00:100:85:0")->ignore
  run.log(300.0, "271 10F:40000011:0:00:00:85:100:0")->ignore
  run.log(400.0, "271 10F:40000010:0:00:00:100:100:0")->ignore
  run.log(500.0, tether("013F", "40000010"))->ignore
  equal(run.log(600.0, tether("0140", "40000011")).alerts, [])
})

check("r6s", "does not restore pre-wipe placements when the next Double Style starts", () => {
  let run = driver()
  run.log(100.0, "271 10F:40000010:0:00:00:100:85:0")->ignore
  run.log(200.0, "271 10F:40000011:0:00:00:85:100:0")->ignore
  run.log(300.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  run.log(400.0, cast("93CA"))->ignore
  run.log(500.0, tether("013F", "40000010"))->ignore
  let frame = run.log(600.0, tether("0140", "40000011"))
  equal(frame.alerts, [])
  equal(frame.ruleTrace->Array.some(({reason}) => reason == "insufficientEvidence"), true)
})

[
  (110.0, 90.0, 111.0, 91.0, "NE", "cloudCw", "S"),
  (110.0, 90.0, 109.0, 89.0, "NE", "cloudCcw", "NW"),
  (90.0, 90.0, 91.0, 89.0, "NW", "cloudCw", "NE"),
  (90.0, 90.0, 89.0, 91.0, "NW", "cloudCcw", "S"),
  (100.0, 110.0, 99.0, 110.0, "S", "cloudCw", "NW"),
  (100.0, 110.0, 101.0, 110.0, "S", "cloudCcw", "NE"),
]->Array.forEach(((x, y, moveX, moveY, spawn, messageKey, dir)) =>
  check(
    "r6s",
    `tracks cloud rotation from (${Driver.text(x)}, ${Driver.text(y)}) towards (${Driver.text(
        moveX,
      )}, ${Driver.text(moveY)})`,
    () => {
      let run = driver()
      partial(
        run.log(
          100.0,
          `AddCombatant 03:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:${Driver.text(
              x,
            )}:${Driver.text(y)}:0:0`,
        ).alerts,
        [{"messageKey": "cloud", "values": {"dir": spawn}}],
      )
      let move = `270 10E:40000020:0:0002:0014:${Driver.text(moveX)}:${Driver.text(moveY)}:0`
      equal(run.log(200.0, move).alerts, [])
      run.log(
        300.0,
        `StartsCasting 14:40000020:Tempest Piece:A69B:Action:40000020:Tempest Piece:1.50:${Driver.text(
            x,
          )}:${Driver.text(y)}:0:0`,
      )->ignore
      partial(
        run.log(400.0, move).alerts,
        [{"messageKey": messageKey, "dueMs": 400.0, "values": {"dir": dir}}],
      )
      equal(run.log(500.0, move).alerts, [])
    },
  )
)

check("r6s", "stops cloud rotation advice after the fifth explosion", () => {
  let run = driver()
  run.log(
    100.0,
    "AddCombatant 03:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:110:90:0:0",
  )->ignore
  for roundIndex in 1 to 5 {
    let explosion = Int.toFloat(roundIndex)
    run.log(
      explosion *. 1000.0,
      "StartsCasting 14:40000020:Tempest Piece:A69B:Action:40000020:Tempest Piece:1.50:110:90:0:0",
    )->ignore
    partial(
      run.log(explosion *. 1000.0 +. 100.0, "270 10E:40000020:0:0002:0014:111:91:0").alerts,
      explosion < 5.0 ? [{"messageKey": "cloudCw"}] : [],
    )
  }
})

[
  "RemoveCombatant 04:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:110:90:0:0",
  "Director 21:80000000:4000000F:00:00:00:00",
]->Array.forEach(reset =>
  check("r6s", `clears cloud evidence on ${reset}`, () => {
    let run = driver()
    let spawn = "AddCombatant 03:40000020:Tempest Piece:00:64:0000:00::13827:0:100:100:0:0:0:0:110:90:0:0"
    run.log(100.0, spawn)->ignore
    run.log(
      200.0,
      "StartsCasting 14:40000020:Tempest Piece:A69B:Action:40000020:Tempest Piece:1.50:110:90:0:0",
    )->ignore
    run.log(300.0, reset)->ignore
    equal(run.log(400.0, "270 10E:40000020:0:0002:0014:111:91:0").alerts, [])
    partial(run.log(500.0, spawn).alerts, [{"messageKey": "cloud", "values": {"dir": "NE"}}])
  })
)

check(
  "r6s",
  "does not carry the first-wave tower boundary or partial locations across a wipe",
  () => {
    let run = driver()
    run.log(100.0, effect("00080004", "49"))->ignore
    ["59", "5A", "5B", "5C", "5D", "5E", "5F"]->Array.forEach(location => {
      run.log(200.0, effect("00020001", location))->ignore
    })
    run.log(300.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
    equal(run.log(400.0, effect("00020001", "60")).alerts, [])
    run.log(500.0, effect("00080004", "49"))->ignore
    equal(run.log(600.0, effect("00020001", "60")).alerts, [])
    ["49", "4A", "4B", "59", "5A", "5B"]->Array.forEach(location => {
      run.log(700.0, effect("00020001", location))->ignore
    })
    partial(run.log(800.0, effect("00020001", "4C")).alerts, [{"messageKey": "towersNW"}])
  },
)

check("r6s", "waits for eight distinct second-wave tower locations", () => {
  let run = driver()
  equal(run.log(100.0, effect("00020001", "49")).alerts, [])
  run.log(200.0, effect("00080004", "49"))->ignore
  ["59", "59", "5A", "5B", "5C", "5D", "5E", "5F"]->Array.forEach(location => {
    equal(run.log(300.0, effect("00020001", location)).alerts, [])
  })
  partial(run.log(400.0, effect("00020001", "60")).alerts, [{"messageKey": "towersSouth"}])
  equal(run.log(500.0, effect("00020001", "49")).alerts, [])
  run.log(600.0, effect("00080004", "49"))->ignore
  ["49", "4A", "4B", "4C", "51", "52", "53", "54"]->Array.forEach(location =>
    equal(run.log(700.0, effect("00020001", location)).alerts, [])
  )
})

check("r6s", "moves the Heating Up deadline on refresh and skips a cleared defamation", () => {
  let run = driver()
  let heating = Input.gain("1166", boss, player, Some("00"), Some(20.0))
  run.log(100.0, heating)->ignore
  run.log(1100.0, heating)->ignore
  equal(run.tick(15100.0).alerts, [])
  run.log(
    15500.0,
    "StatusRemove 1E:1166:Effect:0.00:40000001:Sugar Riot:10FF0001:Player:00:50000:50000",
  )->ignore
  equal(run.tick(16100.0).alerts, [])
})

check("r6s", "keeps only the current Color Clash and allows a later repeat", () => {
  let run = driver()
  run.log(100.0, cast("A68B"))->ignore
  run.log(300.0, cast("A68D"))->ignore
  run.log(500.0, cast("A68D"))->ignore
  equal(run.tick(18100.0).alerts, [])
  partial(run.tick(18300.0).alerts, [{"messageKey": "global.stackWithPartner"}])
  equal(run.tick(18500.0).alerts, [])
  run.log(25000.0, cast("A68B"))->ignore
  partial(run.tick(43000.0).alerts, [{"messageKey": "global.healerGroups"}])
})

check("r6s", "counts both edges of the northeast tower region", () => {
  let run = driver()
  run.log(100.0, effect("00080004", "49"))->ignore
  ["51", "52", "57", "50", "59", "5A", "60"]->Array.forEach(location => {
    equal(run.log(200.0, effect("00020001", location)).alerts, [])
  })
  partial(run.log(300.0, effect("00020001", "58")).alerts, [{"messageKey": "towersNE"}])
})
