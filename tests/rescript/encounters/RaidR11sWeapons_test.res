open TyrantSavageFixture
open TyrantSavageWeapons
let weapons: array<TyrantSavageState.weapon> = [
  {id: "40000010", kind: TyrantSavageState.HealerGroups, x: 100.0, y: 80.0, heading: 0.0},
  {id: "40000011", kind: Stack, x: 120.0, y: 100.0, heading: CompassGeometry.pi /. 4.0},
  {id: "40000012", kind: Protean, x: 80.0, y: 100.0, heading: 0.0},
]
let params = ["11D1", "11D2", "11D3"]
let collect = (test: Driver.driver, at) => {
  weapons->Array.forEachWithIndex((weapon, ordinal) => {
    let index = Int.toFloat(ordinal)
    test.log(
      at +. index,
      position(weapon.id, weapon.x, weapon.y, ~heading=weapon.heading, ()),
    )->ignore
  })
  weapons->Array.forEachWithIndex((weapon, ordinal) => {
    let index = Int.toFloat(ordinal)
    test.log(
      at +. 10.0 +. index,
      control(weapon.id, params->Array.get(ordinal)->Option.getOr("11D1")),
    )->ignore
  })
}
[0.0, 1.0]->Array.forEach(round =>
  check(
    "r11s-weapons",
    `does not attach replacement actor positions to pending weapon sequence ${Driver.text(round)}`,
    () => {
      let test = driver()
      if round == 1.0 {
        collect(test, 100.0)->ignore
        test.tick(212.0)->ignore
      }
      collect(test, 1000.0)->ignore
      test.log(1050.0, "261 105:Remove:40000010")->ignore
      test.log(1060.0, "261 105:Add:40000010")->ignore
      test.log(1070.0, position("40000010", 100.0, 80.0, ~heading=0.0, ()))->ignore
      let dueMs = round == 0.0 ? 1112.0 : 11612.0
      let result = test.tick(dueMs)
      equal(result.alerts, [])
      partial(result.sharedState, {"weaponMechCount": round})
      test.log(dueMs +. 100.0, control("40000010", "11D1"))->ignore
      let nextDueMs = dueMs +. 100.0 +. (round == 0.0 ? 100.0 : 10600.0)
      partial(
        test.tick(nextDueMs).alerts,
        [
          {
            "messageKey": "weaponOrder",
            "dueMs": nextDueMs,
            "durationMs": 20900.0,
            "values": {"first": "healerGroups", "second": "stack", "third": "protean"},
          },
        ],
      )
    },
  )
)

check("r11s-weapons", "orders weapon axes independently of packet order", () => {
  [
    weapons,
    [
      EncounterScenario.at(weapons, 2),
      EncounterScenario.at(weapons, 0),
      EncounterScenario.at(weapons, 1),
    ],
    [
      EncounterScenario.at(weapons, 1),
      EncounterScenario.at(weapons, 2),
      EncounterScenario.at(weapons, 0),
    ],
  ]->Array.forEach(candidates => {
    equal(
      weaponOrder(candidates)->Option.map(
        ((first, second, third)) =>
          [first, second, third]->Array.map(weapon => Driver.text(weapon.TyrantSavageState.kind)),
      ),
      ["healerGroups", "stack", "protean"],
    )
  })
  equal(weaponOrder([]), None)
  equal(weaponOrder(weapons->Array.slice(~start=0, ~end=2)), None)
})

check("r11s-weapons", "does not count a differently cased signal as a second weapon", () => {
  let test = driver()
  test.log(100.0, position("4000001A", 100.0, 80.0, ~heading=0.0, ()))->ignore
  test.log(110.0, control("4000001A", "11D1"))->ignore
  test.tick(210.0)->ignore
  test.log(220.0, control("4000001a", "11D1"))->ignore
  test.tick(320.0)->ignore
  test.log(
    330.0,
    position("4000001B", 120.0, 100.0, ~heading=CompassGeometry.pi /. 4.0, ()),
  )->ignore
  test.log(340.0, control("4000001B", "11D2"))->ignore
  equal(test.tick(440.0).alerts, [])
  test.log(450.0, position("4000001C", 80.0, 100.0, ~heading=0.0, ()))->ignore
  test.log(460.0, control("4000001C", "11D3"))->ignore
  partial(
    test.tick(560.0).alerts,
    [
      {
        "messageKey": "weaponOrder",
        "values": {"first": "healerGroups", "second": "stack", "third": "protean"},
      },
    ],
  )
})

check(
  "r11s-weapons",
  "collects both normal sequences, calls the second early, and delays it 10.6 seconds",
  () => {
    let test = driver()
    collect(test, 100.0)->ignore
    equal(test.tick(211.0).alerts, [])
    partial(
      test.tick(212.0).alerts,
      [
        {
          "messageKey": "weaponOrder",
          "durationMs": 20900.0,
          "values": {"first": "healerGroups", "second": "stack", "third": "protean"},
        },
      ],
    )
    partial(
      test.log(1000.0, control("40000010", "11D1")).alerts,
      [{"messageKey": "weaponEarly", "values": {"direction": "N", "mechanic": "healerGroups"}}],
    )
    test.log(1001.0, control("40000011", "11D2"))->ignore
    test.log(1002.0, control("40000012", "11D3"))->ignore
    equal(test.tick(11601.0).alerts, [])
    partial(test.tick(11602.0).alerts, [{"messageKey": "weaponOrder"}])
    equal(test.tick(12000.0).contentFailures, [])
  },
)

check("r11s-weapons", "preserves all six ultimate delays, durations and movement suffixes", () => {
  let test = driver()
  collect(test, 100.0)->ignore
  test.tick(212.0)->ignore
  collect(test, 1000.0)->ignore
  test.tick(11612.0)->ignore
  let at = ref(12000.0)
  let timings = [
    (0.0, 8700.0, "weaponTypehealerGroups"),
    (4700.0, 5100.0, "weaponTypestack"),
    (5800.0, 5100.0, "weaponMove"),
    (6900.0, 5100.0, "weaponMove"),
    (8000.0, 5100.0, "weaponTypestack"),
    (9100.0, 5100.0, "weaponBait"),
  ]
  timings->Array.forEachWithIndex(((delay, durationMs, messageKey), ordinal) => {
    let _index = Int.toFloat(ordinal)
    let observed = test.log(
      at.contents,
      control(
        `4000002${Int.toString(ordinal)}`,
        params->Array.get(mod(ordinal, 3))->Option.getOr("11D1"),
      ),
    )
    let result = if delay > 0.0 {
      let early = test.tick(at.contents +. delay -. 1.0)
      if early.alerts->Array.length != 0 {
        JsError.throwWithMessage("Ultimate warning arrived early")
      }
      test.tick(at.contents +. delay)
    } else {
      observed
    }
    partial(
      result.alerts,
      [{"messageKey": messageKey, "durationMs": durationMs, "countdownMs": durationMs}],
    )
    at := at.contents +. delay +. 100.0
  })
})

check(
  "r11s-weapons",
  "selects movement and gust bait from execution state when Ultimate calls overlap",
  () => {
    let test = driver()
    collect(test, 100.0)->ignore
    test.tick(212.0)->ignore
    collect(test, 1000.0)->ignore
    test.tick(11612.0)->ignore
    test.log(12000.0, control("40000020", "11D1"))->ignore
    test.log(13000.0, control("40000021", "11D3"))->ignore
    test.log(14000.0, control("40000022", "11D3"))->ignore
    partial(
      test.tick(17700.0).alerts,
      [{"messageKey": "weaponTypeprotean", "durationMs": 5100.0, "countdownMs": 5100.0}],
    )
    partial(
      test.tick(18700.0).alerts,
      [{"messageKey": "weaponMove", "durationMs": 5100.0, "countdownMs": 5100.0}],
    )
    test.log(19000.0, control("40000023", "11D3"))->ignore
    test.log(20000.0, control("40000024", "11D3"))->ignore
    test.log(21000.0, control("40000025", "11D3"))->ignore
    partial(test.tick(25900.0).alerts, [{"messageKey": "weaponMove"}])
    partial(test.tick(26900.0).alerts, [{"messageKey": "weaponMove"}])
    partial(
      test.tick(27900.0).alerts,
      [{"messageKey": "weaponBait", "durationMs": 5100.0, "countdownMs": 5100.0}],
    )
  },
)

check(
  "r11s-weapons",
  "rejects missing and stale weapon positions and cancels pending sequences on wipe",
  () => {
    let absent = driver()
    absent.log(100.0, control("40000010", "11D1"))->ignore
    partial(absent.tick(200.0).ruleTrace, [{"reason": "insufficientEvidence"}])
    let stale = driver()
    stale.log(100.0, position("40000010", 100.0, 80.0, ()))->ignore
    stale.log(30200.0, control("40000010", "11D1"))->ignore
    equal(stale.tick(30300.0).alerts, [])
    let reset = driver()
    collect(reset, 100.0)->ignore
    reset.log(150.0, wipe)->ignore
    equal(reset.tick(300.0).alerts, [])
    collect(reset, 400.0)->ignore
    partial(reset.tick(512.0).alerts, [{"messageKey": "weaponOrder"}])
  },
)

check("r11s-weapons", "does not reuse a previous pull's world positions after a wipe", () => {
  let test = driver()
  collect(test, 100.0)->ignore
  test.tick(212.0)->ignore
  test.log(300.0, wipe)->ignore
  weapons->Array.forEachWithIndex((weapon, ordinal) => {
    let index = Int.toFloat(ordinal)
    test.log(
      400.0 +. index,
      control(weapon.id, params->Array.get(ordinal)->Option.getOr("11D1")),
    )->ignore
  })
  equal(test.tick(502.0).alerts, [])
  collect(test, 600.0)->ignore
  partial(test.tick(712.0).alerts, [{"messageKey": "weaponOrder"}])
})
