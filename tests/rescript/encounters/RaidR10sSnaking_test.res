open RedHotSavageFixture
let openingDriver = () => {
  let test = driver()
  test.log(0.0, "260 104:1:0:1:1")->ignore
  test.log(0.0, "260 104:1:1:1:1")->ignore
  test
}
["cast", "action"]->Array.forEach(kind =>
  check("r10s-snaking", `establishes the opening with a ${kind} before any flags`, () => {
    let test = driver()
    test.log(100.0, kind == "cast" ? cast("B5D9", ()) : action("B5D9", ~source=red, ()))->ignore
    for roundIndex in 1 to 5 {
      let round = Int.toFloat(roundIndex)
      test.log(round *. 1000.0, mapEffect("00200010", ()))->ignore
      test.log(round *. 1000.0 +. 1.0, action("B5D9", ~source=red, ()))->ignore
      let frame = test.log(round *. 1000.0 +. 2.0, mapEffect("02000100", ()))
      partial(frame.alerts, [{"messageKey": round <= 4.0 ? "snakingPair" : "snakingSwap"}])
    }
  })
)

[
  ("en", "Water: Stack/Fire: Protean (Swap order unknown)"),
  ("ko", "물: 모이기/불: 8방향 산개 (교대 순서 알 수 없음)"),
]->Array.forEach(((language, text)) =>
  checkAsync(
    "r10s-snaking",
    `keeps observed mechanics but no invented swap order in ${language} on a cut start`,
    async () => {
      let test = driver()
      test.log(0.0, "260 104:1:1:1:1")->ignore
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      for roundIndex in 1 to 6 {
        let round = Int.toFloat(roundIndex)
        test.log(round *. 1000.0, mapEffect("00200010", ()))->ignore
        test.log(round *. 1000.0 +. 1.0, action("B5D9", ~source=red, ()))->ignore
        let alert = EncounterScenario.at(
          test.log(round *. 1000.0 +. 2.0, mapEffect("02000100", ())).alerts,
          0,
        )
        partial(
          alert,
          {
            "messageKey": "snakingPairUnknown",
            "durationMs": 6000.0,
            "dueMs": round *. 1000.0 +. 2.0,
          },
        )
        equal(
          translatedMessage(locale, alert.messageKey, Some({values: ?renderValues(alert)})),
          Some(text),
        )
      }
    },
  )
)

check("r10s-snaking", "drops the old opening and pending element on wipe", () => {
  let test = openingDriver()
  test.log(100.0, mapEffect("00200010", ()))->ignore
  test.log(200.0, wipe)->ignore
  equal(test.log(300.0, mapEffect("02000100", ())).alerts, [])
  partial(test.log(400.0, mapEffect("00200010", ())).alerts, [{"messageKey": "snakingPairUnknown"}])
})

["B381", "B5AE"]->Array.forEach(phase =>
  check(
    "r10s-snaking",
    `does not assume an opening after phase ${phase} even with a known pull`,
    () => {
      let test = openingDriver()
      test.log(50.0, action("B5D9", ~source=red, ()))->ignore
      test.log(100.0, action(phase, ~source=red, ()))->ignore
      test.log(200.0, action("B5D9", ~source=red, ()))->ignore
      test.log(300.0, mapEffect("00200010", ()))->ignore
      partial(
        test.log(400.0, mapEffect("02000100", ())).alerts,
        [{"messageKey": "snakingPairUnknown"}],
      )
    },
  )
)

[("00200010", "00020001", "08000400"), ("02000100", "08000400", "00020001")]->Array.forEach(((
  first,
  repeated,
  other,
)) =>
  check(
    "r10s-snaking",
    `does not pair two observations of the same element: ${first} then ${repeated}`,
    () => {
      let test = openingDriver()
      test.log(100.0, mapEffect(first, ()))->ignore
      equal(test.log(200.0, mapEffect(repeated, ())).alerts, [])
      partial(
        test.log(300.0, mapEffect(other, ())).alerts,
        [
          {
            "messageKey": "snakingPairUnknown",
            "values": {
              "firstElement": "water",
              "firstMechanic": "protean",
              "secondElement": "fire",
              "secondMechanic": "stack",
            },
          },
        ],
      )
    },
  )
)

let waters = [
  {"flag": "00020001", "mechanic": "protean"},
  {"flag": "00200010", "mechanic": "stack"},
  {"flag": "00800040", "mechanic": "buster"},
]
let fires = [
  {"flag": "02000100", "mechanic": "protean"},
  {"flag": "08000400", "mechanic": "stack"},
  {"flag": "20001000", "mechanic": "buster"},
]
waters->Array.forEach(water =>
  check(
    "r10s-snaking",
    `pairs water ${Driver.text(
        water["mechanic"],
      )} with every fire mechanic in either arrival order`,
    () => {
      fires->Array.forEach(
        fire => {
          [false, true]->Array.forEach(
            waterFirst => {
              let test = openingDriver()
              let first = waterFirst ? water["flag"] : fire["flag"]
              let second = waterFirst ? fire["flag"] : water["flag"]
              equal(test.log(100.0, mapEffect(first, ())).alerts, [])
              let paired = test.log(101.0, mapEffect(second, ()))
              partial(
                paired.alerts,
                [
                  {
                    "messageKey": "snakingPair",
                    "severity": "info",
                    "durationMs": 6000.0,
                    "values": {
                      "firstElement": "water",
                      "firstMechanic": water["mechanic"],
                      "secondElement": "fire",
                      "secondMechanic": fire["mechanic"],
                    },
                  },
                ],
              )
              equal(paired.contentFailures, [])
              equal(test.log(200.0, mapEffect(water["flag"], ())).alerts, [])
            },
          )
        },
      )
    },
  )
)

check(
  "r10s-snaking",
  "preserves early counts and later healer, tank, melee and ranged swaps",
  () => {
    let test = openingDriver()
    let clock = ref(0.0)
    let nextAt = () => {
      clock := clock.contents +. 1.0
      clock.contents
    }
    let pair = (water, ~fire="02000100", ()) => {
      test.log(nextAt(), mapEffect(water, ()))->ignore
      test.log(nextAt(), mapEffect(fire, ()))
    }
    for _round in 1 to 4 {
      partial(pair("00200010", ()).alerts, [{"messageKey": "snakingPair"}])
    }
    partial(pair("00800040", ~fire="20001000", ()).alerts, [{"messageKey": "snakingPair"}])
    partial(
      pair("00200010", ()).alerts,
      [{"messageKey": "snakingSwap", "values": {"mechanic": "stack", "role": "healer"}}],
    )
    partial(
      pair("00800040", ~fire="20001000", ()).alerts,
      [{"messageKey": "snakingSwap", "values": {"mechanic": "buster", "role": "tank"}}],
    )
    partial(
      pair("00020001", ()).alerts,
      [{"messageKey": "snakingSwap", "values": {"mechanic": "protean", "role": "melee"}}],
    )
    partial(
      pair("00800040", ~fire="20001000", ()).alerts,
      [{"messageKey": "snakingSwap", "values": {"mechanic": "buster", "role": "tank"}}],
    )
    partial(
      pair("00200010", ()).alerts,
      [{"messageKey": "snakingSwap", "values": {"mechanic": "stack", "role": "ranged"}}],
    )
  },
)

[false, true]->Array.forEach(waterFirst =>
  check(
    "r10s-snaking",
    `advances all four opening busters with water-first=${Driver.text(waterFirst)}`,
    () => {
      let test = openingDriver()
      let clock = ref(0.0)
      let nextAt = () => {
        clock := clock.contents +. 1.0
        clock.contents
      }
      for _round in 1 to 4 {
        let first = waterFirst ? "00200010" : "20001000"
        let second = waterFirst ? "20001000" : "00200010"
        test.log(nextAt(), mapEffect(first, ()))->ignore
        let result = test.log(nextAt(), mapEffect(second, ()))
        partial(result.alerts, [{"messageKey": "snakingPair"}])
      }
      test.log(nextAt(), mapEffect("00200010", ()))->ignore
      partial(
        test.log(nextAt(), mapEffect("02000100", ())).alerts,
        [{"messageKey": "snakingSwap", "values": {"role": "healer"}}],
      )
    },
  )
)

["16", "0F", "10", "15", "0E", "11", "14", "13", "12"]->Array.forEach(slot =>
  check("r10s-snaking", `accepts snaking slot ${slot} and ignores unrelated effects`, () => {
    let test = openingDriver()
    test.log(1.0, mapEffect("00020001", ~location=slot, ()))->ignore
    partial(
      test.log(2.0, mapEffect("08000400", ~location=slot, ())).alerts,
      [{"messageKey": "snakingPair"}],
    )
    equal(test.log(3.0, mapEffect("00020001", ~location="FF", ())).alerts, [])
    equal(test.log(4.0, mapEffect("00000000", ~location=slot, ())).alerts, [])
    equal(test.log(5.0, mapEffect("00020001", ~location=slot, ())).alerts, [])
  })
)

[
  ("02", "00800040", "N", "stack"),
  ("02", "08000400", "N", "spread"),
  ("04", "00800040", "S", "stack"),
  ("04", "08000400", "S", "spread"),
]->Array.forEach(((slot, flags, direction, mechanic)) =>
  check("r10s-snaking", `calls Deep Varial for slot ${slot} / flags ${flags}`, () => {
    let result = driver().log(100.0, mapEffect(flags, ~location=slot, ()))
    partial(
      result.alerts,
      [
        {
          "messageKey": "deepVarial",
          "severity": "info",
          "values": {"direction": direction, "mechanic": mechanic},
        },
      ],
    )
    equal(result.contentFailures, [])
  })
)

check("r10s-snaking", "late opening evidence cannot restore a round lost to repeated fire", () => {
  let test = openingDriver()
  test.log(100.0, mapEffect("02000100", ()))->ignore
  test.log(200.0, mapEffect("08000400", ()))->ignore
  test.log(300.0, cast("B5D9", ()))->ignore
  partial(
    test.log(400.0, mapEffect("00020001", ())).alerts,
    [
      {
        "messageKey": "snakingPairUnknown",
        "values": {"firstMechanic": "protean", "secondMechanic": "stack"},
      },
    ],
  )
  test.log(500.0, mapEffect("00800040", ()))->ignore
  partial(test.log(600.0, mapEffect("02000100", ())).alerts, [{"messageKey": "snakingPairUnknown"}])
})
