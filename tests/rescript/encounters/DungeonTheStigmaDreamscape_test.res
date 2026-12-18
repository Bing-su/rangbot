open EndwalkerDungeonScenario
let entry = registration("ew-dungeon-the-stigma-dreamscape")
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other Player"}
let omega: Input.actor = {id: "40000001", name: "Proto-Omega"}
let missile: Input.actor = {id: "40000003", name: "Mark II Guided Missile"}
let stigma: Input.actor = {id: "40000004", name: "Stigma-4"}
let punch: Input.actor = {id: "40000005", name: "Proto-rocket Punch"}
let seal = arena => `SystemLogMessage 29:80000001:7DC:0:${arena}:F`
let wipe = "SystemLogMessage 29:80000001:7DE:0:ED2:F"
let exit = "260 104:0:0:0:1"
let defeat = "Death 19:40000004:Stigma-4:10000001:Player"
let marker = (id, target: Input.actor) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
let dragonSpawn = (x, ~name="Hybrid Dragon", ()) =>
  `03|2021-04-26T14:11:31.0200000-04:00|40000006|${Driver.text(
      name,
    )}|24|46|0000|28|Jenova|0|0|100|100|0|1000|0|0|${Driver.text(
      x,
    )}|0|0|0|c0e6f1c201e7285884fb6bf107c533ee`
let start = (~logLanguage="en", ()) => {
  let driver = createDriver(entry, "stigma", Some(logLanguage), None)
  driver.next(Driver.wire(Input.zone(1.0, 0.0, "3DA")))->ignore
  driver.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 1.0,
      "playerId": player.id,
      "job": JobIds.jobIds.whm->Int.toFloat,
    }),
  )->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  driver
}
check(
  "the-stigma-dreamscape",
  "keeps independent cast alerts with no seal or trustworthy timeline anchor",
  () => {
    let driver = start()
    let first = driver.log(100.0, Input.cast("6320", omega, None, None))
    partial(first.alerts, [{"messageKey": "global.goLeft", "dueMs": 100.0}])
    equal(running(first), Some(false))
    driver.log(65600.0, Input.action("6327", missile, None))->ignore
    equal(driver.upcoming(), [])
    equal(driver.failures, [])
  },
)

[0.0, 1.0]->Array.forEach(firstIndex =>
  check(
    "the-stigma-dreamscape",
    `restarts Iron Kiss once when the first received row is index ${Driver.text(firstIndex)}`,
    () => {
      let driver = start()
      driver.log(100.0, seal("ECF"))->ignore
      driver.log(65700.0, Input.action("6327", missile, None))->ignore
      let row = targetIndex =>
        Input.action("6327", missile, Some({actionSequence: "1234", targetIndex, targetCount: 3.0}))
      let first = driver.log(120500.0, row(firstIndex))
      contains(
        driver.upcoming(),
        someObject({"id": "proto-omega/rotation/electric-slide-730", "remainingMs": 7400.0}),
      )
      let later = driver.log(120501.0, row(firstIndex +. 1.0))
      equal(
        timelineFrame(later)
        ->Option.map(frame => frame.TimelineState.scopes)
        ->Option.map(values => values->Array.map(({id}) => id)),
        timelineFrame(first)
        ->Option.map(frame => frame.TimelineState.scopes)
        ->Option.map(values => values->Array.map(({id}) => id)),
      )
      contains(
        driver.upcoming(),
        someObject({"id": "proto-omega/rotation/electric-slide-730", "remainingMs": 7399.0}),
      )
      equal(driver.failures, [])
    },
  )
)

[
  ("21 Plasmafodder", "6435", None),
  ("22 Plasmafodder", "6435", Some({Input.targetIndex: 1.0, targetCount: 3.0})),
  ("AI Takeover with no Plasmafodder", "6429", None),
  ("Multi-AI Takeover with no Plasmafodder", "6C4B", None),
]->Array.forEach(((_label, id, options)) =>
  check(
    "the-stigma-dreamscape",
    `gates dragon spawn advice on ${_label} rather than the seal`,
    () => {
      let driver = start()
      driver.log(100.0, seal("ED2"))->ignore
      equal(driver.log(200.0, dragonSpawn(25.0, ())).alerts, [])
      driver.log(10000.0, Input.action(id, stigma, options))->ignore
      partial(
        driver.log(15000.0, dragonSpawn(25.0, ())).alerts,
        [{"messageKey": "global.direction.E", "severity": "info", "dueMs": 15000.0}],
      )
      partial(
        driver.log(37000.0, dragonSpawn(-25.0, ())).alerts,
        [{"messageKey": "global.direction.W", "severity": "info", "dueMs": 37000.0}],
      )
      partial(
        driver.log(148400.0, dragonSpawn("", ())).alerts,
        [{"messageKey": "avoidDragonBreath", "severity": "info", "dueMs": 148400.0}],
      )
      equal(driver.failures, [])
    },
  )
)

check(
  "the-stigma-dreamscape",
  "recovers dragon spawn advice without the seal and uses Korean actor aliases",
  () => {
    let driver = start(~logLanguage="ko", ())
    driver.log(200.0, Input.action("6435", {...stigma, name: "스티그마-4"}, None))->ignore
    let spawn = driver.log(300.0, dragonSpawn(-25.0, ~name="혼종 드래곤", ()))
    equal(running(spawn), Some(false))
    partial(spawn.alerts, [{"messageKey": "global.direction.W"}])
    equal(driver.failures, [])
  },
)

[
  ("a wipe", wipe),
  ("combat exit", exit),
  ("the boss's defeat", defeat),
  ("a new seal with wipe and exit omitted", seal("ED2")),
]->Array.forEach(((_label, boundary)) =>
  check("the-stigma-dreamscape", `clears engagement confirmation after ${_label}`, () => {
    let driver = start()
    driver.log(100.0, seal("ED2"))->ignore
    let (first, late) = Input.twoTargetRows("6435", stigma, "1001")
    driver.log(200.0, first)->ignore
    driver.log(3000.0, boundary)->ignore
    driver.log(3200.0, late)->ignore
    equal(driver.log(3500.0, dragonSpawn(-25.0, ())).alerts, [])
    driver.log(4000.0, Input.action("6429", stigma, None))->ignore
    partial(
      driver.log(4500.0, dragonSpawn(25.0, ())).alerts,
      [{"messageKey": "global.direction.E"}],
    )
    equal(driver.failures, [])
  })
)

[("6432", "global.getIn"), ("6434", "global.getOut")]->Array.forEach(((id, key)) =>
  check(
    "the-stigma-dreamscape",
    `delivers Electromagnetic Release ${id} four seconds before the effect`,
    () => {
      let driver = start()
      let cast = Input.cast(id, stigma, None, None)->String.replace(":1.50:", ":9.70:")
      equal(driver.log(100.0, cast).alerts, [])
      equal(driver.tick(5799.0).alerts, [])
      partial(driver.tick(5800.0).alerts, [{"messageKey": key, "dueMs": 5800.0}])
      equal(driver.failures, [])
    },
  )
)

[
  ("death", "Death 19:400000AB:Stigma-4:10000001:Player"),
  ("removal", "RemoveCombatant 04:400000AB:Stigma-4:0:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0"),
]->Array.forEach(((kind, boundary)) =>
  check(
    "the-stigma-dreamscape",
    `closes Stigma-4's engagement and pending release after ${kind} with a differently cased ID`,
    () => {
      let driver = start()
      let boss = {...stigma, id: "400000ab"}
      driver.log(100.0, seal("ED2"))->ignore
      driver.log(200.0, Input.action("6435", boss, None))->ignore
      driver.log(
        300.0,
        Input.cast("6434", boss, None, None)->String.replace(":1.50:", ":9.70:"),
      )->ignore
      driver.log(2000.0, boundary)->ignore
      equal(driver.log(2100.0, dragonSpawn(25.0, ())).alerts, [])
      equal(driver.tick(6000.0).alerts, [])
      equal(driver.failures, [])
    },
  )
)

[
  ("a wipe", wipe),
  ("combat exit", exit),
  ("the boss's defeat", defeat),
  ("a new seal with wipe and exit omitted", seal("ED2")),
]->Array.forEach(((_label, boundary)) =>
  check(
    "the-stigma-dreamscape",
    `cancels pending Electromagnetic Release on ${_label} even with no opening seal`,
    () => {
      let driver = start()
      let cast = Input.cast("6434", stigma, None, None)->String.replace(":1.50:", ":9.70:")
      equal(driver.log(100.0, cast).alerts, [])
      driver.log(2000.0, boundary)->ignore
      equal(driver.tick(5800.0).alerts, [])
      equal(driver.failures, [])
    },
  )
)

check("the-stigma-dreamscape", "distinguishes numbered, spread and stack markers by target", () => {
  let driver = start()
  equal(driver.log(100.0, marker("008B", other)).alerts, [])
  partial(
    driver.log(200.0, marker("008B", player)).alerts,
    [{"messageKey": "global.spread", "severity": "info"}],
  )
  partial(
    driver.log(300.0, marker("0121", player)).alerts,
    [{"messageKey": "stackKnockbackSelf", "severity": "info"}],
  )
  partial(
    driver.log(400.0, marker("0121", other)).alerts,
    [
      {
        "messageKey": "stackKnockbackPlayer",
        "severity": "info",
        "values": {"target": "Other Player"},
      },
    ],
  )
  equal(driver.log(500.0, marker("0050", other)).alerts, [])
  partial(
    driver.log(600.0, marker("0050", player)).alerts,
    [{"messageKey": "sniperCannonSelf", "severity": "alert", "values": {"num": 2.0}}],
  )
  equal(driver.failures, [])
})

check("the-stigma-dreamscape", "warns only the guided missile tether and Mindhack targets", () => {
  let driver = start()
  let tether = (target: Input.actor) =>
    `Tether 23:${missile.id}:${missile.name}:${target.id}:${target.name}:0000:0000:0011:10029769:000F:0000`
  equal(driver.log(100.0, tether(other)).alerts, [])
  partial(
    driver.log(200.0, tether(player)).alerts,
    [{"messageKey": "guidedMissileSelf", "severity": "alert"}],
  )
  equal(driver.log(300.0, Input.gain("7A7", stigma, other, None, None)).alerts, [])
  partial(
    driver.log(400.0, Input.gain("7A7", stigma, player, None, None)).alerts,
    [{"messageKey": "mindhackBack", "severity": "info"}],
  )
  equal(driver.failures, [])
})

check(
  "the-stigma-dreamscape",
  "coalesces same-wave Rush casts and still warns on the next wave",
  () => {
    let driver = start()
    partial(
      driver.log(100.0, Input.cast("642D", punch, None, None)).alerts,
      [{"messageKey": "avoidSideDashes", "severity": "alert"}],
    )
    let secondPunch = {...punch, id: "40000007"}
    equal(driver.log(150.0, Input.cast("642D", secondPunch, None, None)).alerts, [])
    partial(
      driver.log(90100.0, Input.cast("642D", secondPunch, None, None)).alerts,
      [{"messageKey": "avoidSideDashes", "severity": "alert"}],
    )
    equal(driver.failures, [])
  },
)

checkAsync(
  "the-stigma-dreamscape",
  "renders uncertain timeline labels and parameterized warnings in both languages",
  async () => {
    let i18n = await ContentRuntime.createI18n("en", entry.catalogs)
    [
      ("Forward Interceptors/Rear Interceptors", "전방 요격 로켓/후방 요격 로켓"),
      ("Multi-AI Takeover", "복합 지원 요청"),
      ("Proto-wave Cannon?", "시험형 파동포?"),
      ("Tread x4", "돌격기동 x4"),
    ]->Array.forEach(((source, korean)) => {
      equal(translatedTimeline(i18n, source, Some({language: "en"})), Some(source))
      equal(translatedTimeline(i18n, source, Some({language: "ko"})), Some(korean))
    })
    let values = dict{"num": ContentRuntime.Number(2.0)}
    equal(
      translatedMessage(i18n, "sniperCannonSelf", Some({language: "en", values})),
      Some("#2 laser on YOU!"),
    )
    equal(
      translatedMessage(i18n, "sniperCannonSelf", Some({language: "ko", values})),
      Some("레이저: 2번"),
    )
  },
)
