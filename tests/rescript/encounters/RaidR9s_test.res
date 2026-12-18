open VampFataleSavageFixture
check(
  "r9s",
  "does not assume personal absence when a pull is observed without player identity",
  () => {
    let test = createDriver(registration, "r9s-no-player", None, None)
    test.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "529"}))->ignore
    test.log(0.0, "260 104:1:0:1:1")->ignore
    test.log(10.0, "260 104:1:1:1:1")->ignore
    partial(test.log(100.0, cast("B39D", ())).alerts, [{"messageKey": "stackUnknown"}])
  },
)

[
  ("en", "B39C", "rolePositionsUnknown", "Check debuff: role positions or avoid"),
  ("ko", "B39C", "rolePositionsUnknown", "디버프 확인: 직업군별 위치 또는 피하기"),
  ("en", "B39D", "stackUnknown", "Check debuff: stack or avoid"),
  ("ko", "B39D", "stackUnknown", "디버프 확인: 모이기 또는 피하기"),
]->Array.forEach(((language, id, messageKey, text)) =>
  checkAsync("r9s", `keeps ${language} ${id} advice conditional on a cut start`, async () => {
    let test = driver()
    test.log(0.0, "260 104:1:1:1:1")->ignore
    test.log(50.0, gain("127A", ~count="00", ~targetId="10FF0002", ()))->ignore
    partial(
      test.log(100.0, cast(id, ())).alerts,
      [
        {
          "messageKey": messageKey,
          "speechKey": messageKey,
          "severity": "info",
          "dueMs": 100.0,
          "durationMs": 3000.0,
        },
      ],
    )
    let locale = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(translatedMessage(locale, messageKey, Some({language: language})), Some(text))
  })
)

[("B39C", "rolePositions", "avoidRolePositions"), ("B39D", "stack", "avoidStack")]->Array.forEach(((
  id,
  normal,
  avoid,
)) =>
  check("r9s", `retains ${id} normal pull behavior and learns a later personal assignment`, () => {
    let test = driver()
    test.log(0.0, "260 104:1:0:1:1")->ignore
    test.log(10.0, "260 104:1:1:1:1")->ignore
    partial(test.log(100.0, cast(id, ())).alerts, [{"messageKey": normal}])
    test.log(200.0, gain("127A", ()))->ignore
    partial(test.log(300.0, cast(id, ())).alerts, [{"messageKey": avoid}])
    partial(test.log(13200.0, cast(id, ())).alerts, [{"messageKey": normal}])
  })
)

check(
  "r9s",
  "replaces uncertain advice with observed personal avoidance and then the source cutoff",
  () => {
    let test = driver()
    partial(test.log(100.0, cast("B39D", ())).alerts, [{"messageKey": "stackUnknown"}])
    test.log(200.0, gain("127A", ()))->ignore
    partial(test.log(300.0, cast("B39D", ())).alerts, [{"messageKey": "avoidStack"}])
    partial(test.log(13200.0, cast("B39D", ())).alerts, [{"messageKey": "stack"}])
  },
)

check("r9s", "does not suppress distinct or repeated casts sharing a raidwide rule", () => {
  let test = driver()
  let ids = ["B384", "B340", "B384", "B333", "B33E", "B344", "B341", "B333"]
  ids->Array.forEachWithIndex((id, ordinal) => {
    let index = Int.toFloat(ordinal)
    partial(
      test.log(100.0 +. index, cast(id, ())).alerts,
      [{"messageKey": index < 3.0 ? "global.aoe" : "global.bigAoe", "dueMs": 100.0 +. index}],
    )
  })
})

[
  ("B384", "global.aoe", "info"),
  ("B34A", "global.getOut", "alert"),
  ("B333", "global.bigAoe", "info"),
  ("B33E", "global.bigAoe", "info"),
  ("B344", "global.bigAoe", "info"),
  ("B340", "global.aoe", "info"),
  ("B341", "global.bigAoe", "info"),
  ("B3A0", "global.getTowers", "alert"),
]->Array.forEach(((id, messageKey, severity)) =>
  check("r9s", `preserves ${id} severity, text and duration`, () => {
    let result = driver().log(100.0, cast(id, ()))
    partial(
      result.alerts,
      [
        {
          "messageKey": messageKey,
          "severity": severity,
          "durationMs": 3000.0,
          "speechKey": messageKey,
        },
      ],
    )
    equal(result.contentFailures, [])
    equal(driver().log(100.0, cast(id, ~source={...boss, name: "Unrelated"}, ())).alerts, [])
  })
)

[0.0, 7.0, 8.0, 9.0, 10.0]->Array.forEach(count =>
  check("r9s", `uses Satisfied count ${Driver.text(count)} for the personal tank cleave`, () => {
    let test = driver()
    test.log(
      100.0,
      gain(
        "1277",
        ~count=hex(count)->String.toUpperCase->String.padStart(2, "0"),
        ~targetId=boss.id,
        (),
      ),
    )->ignore
    partial(
      test.log(200.0, marker("01D4", ())).alerts,
      [
        {
          "messageKey": count >= 8.0 ? "bigTankCleave" : "global.tankCleaveOnYou",
          "severity": "alert",
        },
      ],
    )
    equal(test.log(300.0, marker("01D4", ~targetId="10FF0002", ())).alerts, [])
    test.log(400.0, wipe)->ignore
    partial(test.log(500.0, marker("01D4", ())).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  })
)

[
  (playerId, "Player", "global.stackOnYou"),
  ("10FF0002", "Other Player", "global.stackOnPlayer"),
  ("E0000000", "", "global.stackMarker"),
]->Array.forEach(((id, name, messageKey)) =>
  check("r9s", `supports the stack headmarker without source evidence: ${id}`, () => {
    partial(
      driver().log(100.0, marker("0131", ~targetId=id, ~target=name, ())).alerts,
      [{"messageKey": messageKey, "severity": "alert"}],
    )
  })
)

check("r9s", "announces Aetherletting only for the local player", () => {
  partial(
    driver().log(100.0, marker("028C", ())).alerts,
    [{"messageKey": "aetherlettingOnYou", "severity": "info"}],
  )
  equal(driver().log(100.0, marker("028C", ~targetId="10FF0002", ())).alerts, [])
})

[("B39C", "rolePositions", "avoidRolePositions"), ("B39D", "stack", "avoidStack")]->Array.forEach(((
  id,
  normal,
  avoid,
)) =>
  check(
    "r9s",
    `switches ${id} at the exact early Hell Awaits expiry, independently of the loss line`,
    () => {
      let test = driver()
      test.log(100.0, gain("127A", ()))->ignore
      partial(test.log(200.0, cast(id, ())).alerts, [{"messageKey": avoid, "severity": "info"}])
      partial(test.log(13099.0, cast(id, ())).alerts, [{"messageKey": avoid}])
      test.tick(13100.0)->ignore
      partial(test.log(13101.0, cast(id, ())).alerts, [{"messageKey": normal}])
      let other = driver()
      other.log(100.0, gain("127A", ~count="00", ~targetId="10FF0002", ()))->ignore
      partial(other.log(200.0, cast(id, ())).alerts, [{"messageKey": `${normal}Unknown`}])
    },
  )
)

check("r9s", "clears the Hell Awaits cutoff and the collected first flail on wipe", () => {
  let test = driver()
  test.log(100.0, gain("127A", ()))->ignore
  test.log(200.0, extraCast("B38B", ~x=90.0, ~y=95.0, ()))->ignore
  test.log(300.0, wipe)->ignore
  partial(test.log(350.0, cast("B39D", ())).alerts, [{"messageKey": "stackUnknown"}])
  test.log(400.0, gain("127A", ()))->ignore
  equal(test.log(500.0, extraCast("B38B", ~x=110.0, ~y=120.0, ())).alerts, [])
  test.tick(13100.0)->ignore
  partial(test.log(13101.0, cast("B39D", ())).alerts, [{"messageKey": "avoidStack"}])
})

[("B39C", "rolePositions", "avoidRolePositions"), ("B39D", "stack", "avoidStack")]->Array.forEach(((
  id,
  normal,
  avoid,
)) =>
  check(
    "r9s",
    `keeps the latest personal Hell Awaits cutoff for ${id} without requiring a tick`,
    () => {
      let test = driver()
      test.log(100.0, gain("127A", ()))->ignore
      test.log(1000.0, gain("127A", ()))->ignore
      partial(test.log(13100.0, cast(id, ())).alerts, [{"messageKey": avoid, "dueMs": 13100.0}])
      partial(test.log(13999.0, cast(id, ())).alerts, [{"messageKey": avoid}])
      partial(test.log(14000.0, cast(id, ())).alerts, [{"messageKey": normal, "dueMs": 14000.0}])
    },
  )
)

[
  (95.0, 120.0, "near", "far"),
  (80.0, 105.0, "far", "near"),
  (90.0, 110.0, "far", "far"),
]->Array.forEach(((firstY, secondY, distance1, distance2)) =>
  check(
    "r9s",
    `measures each flail independently at y=${Driver.text(firstY)}/${Driver.text(secondY)}`,
    () => {
      let test = driver()
      equal(test.log(100.0, extraCast("B38B", ~x=90.0, ~y=firstY, ())).alerts, [])
      partial(
        test.log(101.0, extraCast("B38B", ~x=110.0, ~y=secondY, ())).alerts,
        [
          {
            "messageKey": "flails",
            "severity": "info",
            "values": {
              "distance1": distance1,
              "distance2": distance2,
              "first": "NW",
              "second": "SE",
            },
          },
        ],
      )
      equal(test.log(200.0, extraCast("B38B", ~x=90.0, ~y=firstY, ())).alerts, [])
    },
  )
)

check("r9s", "matches the Korean boss independently of the display locale", () => {
  partial(
    driver(~job=24.0, ~logLanguage="ko", ()).log(
      100.0,
      cast("B384", ~source={...boss, name: "뱀프 파탈"}, ()),
    ).alerts,
    [{"messageKey": "global.aoe"}],
  )
})

["en", "ko"]->Array.forEach(language =>
  checkAsync("r9s", `resolves every compound callout in ${language}`, async () => {
    let locale = await ContentRuntime.createI18n(language, registration.catalogs)
    [
      ("halfMoonBig", dict{"first": "right", "second": "left"}),
      (
        "halfMoonCombinedBig",
        dict{"first": "W", "second": "E", "coffin1": "inside", "coffin2": "outside"},
      ),
      ("batsInner", dict{"first": "NNE", "second": "unknown"}),
      ("batsMiddle", dict{"first": "N", "second": "SE", "third": "NNW"}),
      ("flails", dict{"first": "NW", "second": "SE", "distance1": "near", "distance2": "far"}),
    ]->Array.forEach(
      ((key, values)) => {
        let values =
          values
          ->Dict.toArray
          ->Array.map(((id, value)) => (id, ContentRuntime.Text(value)))
          ->Dict.fromArray
        let translated = translatedMessage(locale, key, Some({language, values}))
        equal(translated->Option.isSome, true)
        equal(translated->Option.mapOr(false, text => /\{\{|\$t\(/->RegExp.test(text)), false)
      },
    )
  })
)

check("r9s", "reports a centered flail as unknown without inventing an arena quadrant", () => {
  let test = driver()
  test.log(100.0, extraCast("B38B", ~x=100.0, ~y=100.0, ()))->ignore
  partial(
    test.log(101.0, extraCast("B38B", ~x=90.0, ~y=80.0, ())).alerts,
    [
      {
        "messageKey": "flails",
        "values": {"first": "unknown", "second": "NW", "distance1": "near", "distance2": "far"},
      },
    ],
  )
})

[
  ("en", ["NNE", "ENE", "ESE", "SSE", "SSW", "WSW", "WNW", "NNW"]),
  ("ko", ["1시", "2시", "4시", "5시", "7시", "8시", "10시", "11시"]),
]->Array.forEach(((language, expected)) =>
  checkAsync("r9s", `preserves all intermediate bat sector labels in ${language}`, async () => {
    let locale = await ContentRuntime.createI18n(language, registration.catalogs)
    let sectors = ["NNE", "ENE", "ESE", "SSE", "SSW", "WSW", "WNW", "NNW"]
    equal(
      sectors->Array.map(
        direction =>
          translatedMessage(locale, `batDir${Driver.text(direction)}`, Some({language: language})),
      ),
      expected->Array.map(text => Some(text)),
    )
  })
)
