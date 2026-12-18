open FieldContentScenario
let id = "ew-map-the-excitatron-6000"
let zoneId = "3E8"
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let sphinx: Input.actor = {id: "40000011", name: "Lucky Sphinx"}
let registration = registration(id)
let start = (~language="en", ()) => {
  let run = createDriver(registration, id, Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, zoneId)))->ignore
  run
}
let spawn = (actorId, name, npcNameId) => {
  `AddCombatant 03:${actorId}:${name}:00:64:0000:00::${Driver.text(
      npcNameId,
    )}:1:100:100:0:0:0:0:0:0:0:0`
}
check(
  "the-excitatron-6000",
  "announces the two rare monsters independently and the Mandragoras once per burst",
  () => {
    let run = start()
    let golem = run.log(100.0, spawn("40000001", "Rainbow Golem", 10834.0))
    let supporter = run.log(200.0, spawn("40000002", "Golden Supporter", 10833.0))
    let firstMandragora = run.log(300.0, spawn("40000003", "Exciting Onion", 10835.0))
    let nextMandragora = run.log(400.0, spawn("40000004", "Exciting Egg", 10836.0))
    let duplicate = run.log(1099.0, spawn("40000005", "Rainbow Golem", 10834.0))
    let newGolem = run.log(1100.0, spawn("40000006", "Rainbow Golem", 10834.0))
    partial(
      golem.alerts,
      [{"messageKey": "rareSpawn", "severity": "info", "values": {"name": "Rainbow Golem"}}],
    )
    partial(supporter.alerts, [{"messageKey": "rareSpawn", "values": {"name": "Golden Supporter"}}])
    partial(firstMandragora.alerts, [{"messageKey": "mandragorasSpawn", "severity": "info"}])
    equal(nextMandragora.alerts, [])
    equal(duplicate.alerts, [])
    partial(newGolem.alerts, [{"messageKey": "rareSpawn", "dueMs": 1100.0}])
  },
)

[
  ("6D57", "global.goLeft"),
  ("6D55", "global.goRight"),
  ("6D5F", "global.getIn"),
  ("6D5D", "global.getOut"),
  ("6D5B", "global.goRight"),
  ("6D59", "global.goLeft"),
  ("6DBB", "global.getOut"),
  ("6DBA", "global.getIn"),
]->Array.forEach(((abilityId, messageKey)) =>
  check(
    "the-excitatron-6000",
    `uses Lucky Face's cast ID ${abilityId} without the reversal setup or buff`,
    () => {
      let run = start(~language="ko", ())
      let wrongSource = run.log(100.0, Input.cast(abilityId, sphinx, None, None))
      let face: Input.actor = {id: "40000012", name: "행운의 얼굴"}
      equal(wrongSource.alerts, [])
      partial(
        run.log(200.0, Input.cast(abilityId, face, None, None)).alerts,
        [{"messageKey": messageKey, "severity": "alert", "dueMs": 200.0}],
      )
    },
  )
)

check(
  "the-excitatron-6000",
  "needs an identified personal target before warning about Heart on Fire III",
  () => {
    let run = start()
    let face: Input.actor = {id: "40000012", name: "Lucky Face"}
    equal(run.log(100.0, Input.cast("6D62", face, Some(player), None)).alerts, [])
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 200.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": 19.0,
      }),
    )->ignore
    equal(run.log(300.0, Input.cast("6D62", face, Some(other), None)).alerts, [])
    partial(
      run.log(400.0, Input.cast("6D62", face, Some(player), None)).alerts,
      [{"messageKey": "global.spread", "severity": "info", "dueMs": 400.0}],
    )
  },
)

let frostCast = Input.cast("6D65", sphinx, None, Some({castTimeSeconds: 5.0}))
let frostGain = Input.gain("9EC", sphinx, player, Some("00"), Some(3.0))
let startWithLocalPlayer = () => {
  let run = start()
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 1.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 19.0,
    }),
  )->ignore
  run
}
check(
  "the-excitatron-6000",
  "warns two seconds before the Frost cast ends and coalesces its local gain",
  () => {
    let run = startWithLocalPlayer()
    equal(run.log(1000.0, frostCast).alerts, [])
    equal(run.tick(3999.0).alerts, [])
    partial(
      run.tick(4000.0).alerts,
      [
        {
          "messageKey": "moveAround",
          "speechKey": "moveAround",
          "severity": "alert",
          "dueMs": 4000.0,
          "durationMs": 5000.0,
        },
      ],
    )
    equal(run.log(6000.0, frostGain).alerts, [])
  },
)

check(
  "the-excitatron-6000",
  "matches Frost packets whose caster IDs differ in case and padding",
  () => {
    let run = startWithLocalPlayer()
    let caster = {...sphinx, id: "400000AB"}
    let cast = Input.cast("6D65", {...caster, id: "00400000ab"}, None, Some({castTimeSeconds: 5.0}))
    run.log(1000.0, cast)->ignore
    partial(run.tick(4000.0).alerts, [{"messageKey": "moveAround", "dueMs": 4000.0}])
    equal(run.log(6000.0, Input.gain("9EC", caster, player, Some("00"), Some(3.0))).alerts, [])
  },
)

check(
  "the-excitatron-6000",
  "keeps oversized Frost caster IDs from creating a warning task",
  () => {
    let run = startWithLocalPlayer()
    let caster = {...sphinx, id: "1400000AB"}
    let cast = Input.cast("6D65", caster, None, Some({castTimeSeconds: 5.0}))
    equal(run.log(1000.0, cast).logRuleTasks, [])
    equal(run.tick(4000.0).alerts, [])
    partial(run.failures, [{"hook": "logRule", "reason": "exception"}])
  },
)

checkAsync(
  "the-excitatron-6000",
  "uses the local Freezing Up duration when the Frost cast is missing",
  async () => {
    let run = startWithLocalPlayer()
    equal(run.tick(999.0).alerts, [])
    partial(
      run.log(1000.0, frostGain).alerts,
      [{"messageKey": "moveAround", "dueMs": 1000.0, "durationMs": 3000.0}],
    )
    equal(run.log(1001.0, frostGain).alerts, [])
    partial(
      run.log(4000.0, frostGain).alerts,
      [{"messageKey": "moveAround", "dueMs": 4000.0, "durationMs": 3000.0}],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(translatedMessage(i18n, "moveAround", Some({language: "en"})), Some("Move!"))
    equal(translatedMessage(i18n, "moveAround", Some({language: "ko"})), Some("움직이기!"))
  },
)

check(
  "the-excitatron-6000",
  "falls back after the previous cast warning has expired when the next cast is missing",
  () => {
    let run = startWithLocalPlayer()
    run.log(1000.0, frostCast)->ignore
    partial(run.tick(4000.0).alerts, [{"messageKey": "moveAround", "dueMs": 4000.0}])
    partial(
      run.log(9000.0, frostGain).alerts,
      [{"messageKey": "moveAround", "dueMs": 9000.0, "durationMs": 3000.0}],
    )
    equal(run.log(16000.0, frostCast).alerts, [])
    partial(run.tick(19000.0).alerts, [{"messageKey": "moveAround", "dueMs": 19000.0}])
  },
)

check(
  "the-excitatron-6000",
  "uses an early Freezing Up gain immediately and cancels the scheduled cast warning",
  () => {
    let run = startWithLocalPlayer()
    run.log(1000.0, frostCast)->ignore
    let gain = run.log(3999.0, frostGain)
    partial(gain.alerts, [{"messageKey": "moveAround", "dueMs": 3999.0, "durationMs": 3000.0}])
    equal(gain.logRuleTasks, [])
    equal(run.tick(4000.0).alerts, [])
  },
)

check("the-excitatron-6000", "stays quiet without Frost evidence for this player", () => {
  let run = startWithLocalPlayer()
  let face: Input.actor = {id: "40000012", name: "Lucky Face"}
  run.log(1000.0, Input.gain("9EC", sphinx, other, Some("00"), Some(3.0)))->ignore
  run.log(2000.0, Input.gain("9EC", face, player, Some("00"), Some(3.0)))->ignore
  run.log(3000.0, Input.gain("4E6", sphinx, player, Some("00"), Some(3.0)))->ignore
  run.tick(6000.0)->ignore
  equal(run.alerts, [])
})

[
  ("combat entry", "260 104:0:0:0:0", "260 104:0:1:0:1"),
  ("combat exit", "260 104:0:1:0:1", "260 104:0:0:0:1"),
  ("wipe", "260 104:0:1:0:1", "Director 21:80000000:4000000F:00:00:00:00"),
]->Array.forEach(((_name, initial, boundary)) =>
  check(
    "the-excitatron-6000",
    `cancels a pending Frost warning on ${_name} and accepts the next cast`,
    () => {
      let run = start()
      run.log(100.0, initial)->ignore
      equal(run.log(1000.0, frostCast).logRuleTasks->Array.length, 1)
      run.log(3999.0, boundary)->ignore
      equal(run.tick(4000.0).alerts, [])
      run.log(6000.0, frostCast)->ignore
      partial(run.tick(9000.0).alerts, [{"messageKey": "moveAround", "dueMs": 9000.0}])
    },
  )
)

check(
  "the-excitatron-6000",
  "clears the previous Frost warning's deduplication after a wipe",
  () => {
    let run = startWithLocalPlayer()
    run.log(1000.0, frostCast)->ignore
    partial(run.tick(4000.0).alerts, [{"messageKey": "moveAround", "dueMs": 4000.0}])
    run.log(5000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
    partial(
      run.log(6000.0, frostGain).alerts,
      [{"messageKey": "moveAround", "dueMs": 6000.0, "durationMs": 3000.0}],
    )
  },
)

check("the-excitatron-6000", "announces the first rare spawn again on same-zone entry", () => {
  let run = start()
  let first = run.log(100.0, spawn("40000001", "Rainbow Golem", 10834.0))
  partial(first.alerts, [{"messageKey": "rareSpawn"}])
  run.log(200.0, "Territory 01:3E8:New instance")->ignore
  let next = run.log(300.0, spawn("40000002", "Rainbow Golem", 10834.0))
  partial(next.alerts, [{"messageKey": "rareSpawn", "dueMs": 300.0}])
})
