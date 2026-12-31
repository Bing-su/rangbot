open TyrantSavageFixture
[("B43F", "arenaSplit"), ("B448", "avalanche"), ("B452", "ecliptic")]->Array.forEach(((
  id,
  phase,
)) =>
  check("r11s", `recovers ${Driver.text(phase)} from its action when the cast was missed`, () => {
    let test = driver()
    partial(
      test.log(100.0, action(id)).sharedState,
      {"phase": phase, "tethers": [], "meteorain": Null.null, "stretch": Null.null},
    )
    equal(test.log(200.0, action(id)).sharedState->Option.map(item => item.phase), Some(phase))
    equal(test.log(300.0, cast(id, ())).sharedState->Option.map(item => item.phase), Some(phase))
  })
)

check(
  "r11s",
  "retains later progress across old phase signals and permits a new pull after wipe",
  () => {
    let test = driver()
    test.log(100.0, action("B452"))->ignore
    equal(
      test.log(1200.0, action("B43F")).sharedState->Option.map(item => item.phase),
      Some("ecliptic"),
    )
    equal(
      test.log(2300.0, cast("B448", ())).sharedState->Option.map(item => item.phase),
      Some("ecliptic"),
    )
    equal(test.log(2400.0, wipe).sharedState, Some(Dict.make()))
    equal(
      test.log(2500.0, action("B43F")).sharedState->Option.map(item => item.phase),
      Some("arenaSplit"),
    )
  },
)

check(
  "r11s",
  "uses an observed personal tether after ecliptic recovery for the subsequent stack",
  () => {
    let test = driver()
    let recovered = test.log(100.0, action("B452"))
    equal(
      timelineFrame(recovered)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/charybdistopia-onward"),
    )
    test.log(200.0, tether())->ignore
    partial(test.log(300.0, cast("B45A", ())).alerts, [{"messageKey": "fourWayBehind"}])
  },
)

check("r11s", "accepts localized transition actions but excludes other actors", () => {
  let test = driver()
  test.log(100.0, cast("B448", ()))->ignore
  equal(
    test.log(
      200.0,
      action("B452")->String.replace("The Tyrant", "Other"),
    ).sharedState->Option.map(item => item.phase),
    Some("avalanche"),
  )
  equal(
    test.log(
      300.0,
      action("B452")->String.replace("The Tyrant", "더 타이런트"),
    ).sharedState->Option.map(item => item.phase),
    Some("ecliptic"),
  )
})

[
  ("B406", "global.bigAoe", "info", 3000.0),
  ("B422", "rawSteelAxe", "info", 3000.0),
  ("B423", "rawSteelScythe", "info", 3000.0),
  ("B412", "baitPuddles", "info", 3000.0),
  ("B425", "hpTo1", "info", 3000.0),
  ("B429", "global.bigAoe", "info", 6000.0),
  ("B42B", "sharedTankbuster", "info", 3000.0),
  ("B42F", "goSides", "alert", 3000.0),
  ("B43C", "losMeteors", "alert", 3000.0),
  ("B43F", "flatliner", "info", 3000.0),
  ("B44E", "towerWest", "info", 3000.0),
  ("B450", "towerWest", "info", 3000.0),
  ("B44A", "towerEast", "info", 3000.0),
  ("B44C", "towerEast", "info", 3000.0),
  ("B456", "global.getTowers", "info", 3000.0),
]->Array.forEach(((id, messageKey, severity, durationMs)) =>
  check("r11s", `preserves ${id} callout`, () => {
    let result = driver().log(100.0, cast(id, ()))
    partial(
      result.alerts,
      [
        {
          "messageKey": messageKey,
          "severity": severity,
          "durationMs": durationMs,
          "speechKey": messageKey,
        },
      ],
    )
    equal(result.contentFailures, [])
  })
)

check("r11s", "matches localized boss names and excludes other sources", () => {
  partial(
    driver().log(100.0, cast("B406", ~seconds=1.5, ~source="더 타이런트", ())).alerts,
    [{"messageKey": "global.bigAoe"}],
  )
  equal(driver().log(100.0, cast("B406", ~seconds=1.5, ~source="Other", ())).alerts, [])
})

[
  ("10FF0001", "Player", "global.stackOnYou", None),
  (
    "10FF0002",
    "Other Player",
    "global.stackOnPlayer",
    Some(dict{"player": ContentRuntime.Text("Other Player")}),
  ),
  ("E0000000", "", "global.stackMarker", None),
]->Array.forEach(((id, name, messageKey, values)) =>
  check("r11s", `preserves Crushing Comet target guidance for ${id}`, () => {
    let result = driver().log(
      100.0,
      `StartsCasting 14:40000001:The Tyrant:B415:Crushing Comet:${id}:${name}:5:100:100:0:0`,
    )
    partial(
      result.alerts,
      [
        {
          "messageKey": messageKey,
          "severity": "alert",
          "durationMs": 3000.0,
          "speechKey": messageKey,
        },
      ],
    )
    equal(alertValues(result.alerts->Array.get(0)), values)
    equal(
      result.sharedState->Option.flatMap(state => state->Dict.get("voidStardust")),
      Some("stack"),
    )
    equal(result.contentFailures, [])
  })
)

check("r11s", "reminds gust bait only on the fourth Maelstrom", () => {
  let test = driver()
  let results = Array.fromInitializer(~length=5, ordinal => {
    let index = Int.toFloat(ordinal)
    test.log(
      100.0 +. index,
      `AddCombatant 03:4000001${Driver.text(
          index,
        )}:Maelstrom:00:64:0000:00::1:1:1:1:0:0:0:0:100:100:0:0`,
    )
  })
  equal(
    results->Array.map(result => result.alerts->Array.map(alert => alert.messageKey)),
    [[], [], [], ["baitGust"], []],
  )
})

["008B", "00F4"]->Array.forEach(id =>
  check("r11s", `only alerts the personal ${id} marker`, () => {
    equal(driver().log(100.0, marker(id, ())).alerts->Array.length, 1)
    equal(driver().log(100.0, marker(id, ~target="10FF0002", ())).alerts, [])
  })
)

check("r11s", "only the third assault after a comet schedules a call and wipe cancels it", () => {
  let run = driver()
  run.log(100.0, cast("B419", ()))->ignore
  run.log(2000.0, cast("B415", ()))->ignore
  run.log(4000.0, cast("B41A", ~seconds=1.0, ()))->ignore
  run.log(6000.0, cast("B418", ~seconds=1.0, ()))->ignore
  equal(run.session.logRuleTasks, [])
  run.log(8000.0, cast("B419", ~seconds=1.0, ()))->ignore
  equal(run.session.logRuleTasks->Array.length, 1)
  run.log(8500.0, wipe)->ignore
  equal(run.tick(9000.0).alerts, [])
})

[
  ("personal spread", marker("008B", ()), "puddlesThenStack"),
  ("another player's spread", mark("008B", "10FF0002", "Other Player"), "puddlesThenStack"),
  ("stack", cast("B415", ()), "puddlesThenSpread"),
]->Array.forEach(((first, opening, expected)) =>
  check("r11s", `calls the opposite comet after the third assault (${first} first)`, () => {
    let test = driver()
    test.log(10.0, opening)->ignore
    ["B418", "B419", "B41A"]->Array.forEachWithIndex(
      (id, ordinal) => {
        let index = Int.toFloat(ordinal)
        test.log(100.0 +. index *. 2000.0, cast(id, ~seconds=1.0, ()))->ignore
      },
    )
    equal(test.tick(5099.0).alerts, [])
    partial(
      test.tick(5100.0).alerts,
      [
        {
          "messageKey": expected,
          "dueMs": 5100.0,
          "severity": "info",
        },
      ],
    )
    equal(test.log(6100.0, cast("B418", ~seconds=1.0, ())).alerts, [])
    equal(test.tick(7100.0).alerts, [])
  })
)

check(
  "r11s",
  "preserves delayed AoE and avalanche boundaries and cancels on wipe/source loss",
  () => {
    [Some(wipe), None]->Array.forEach(end => {
      let test = driver()
      test.log(100.0, cast("B7BB", ()))->ignore
      equal(test.tick(3799.0).alerts, [])
      partial(test.tick(3800.0).alerts, [{"messageKey": "danceAoe", "durationMs": 5000.0}])
      test.log(4000.0, cast("B44B", ~seconds=10.0, ()))->ignore
      equal(test.tick(7999.0).alerts, [])
      partial(test.tick(8000.0).alerts, [{"messageKey": "global.dirN"}])
      test.log(9000.0, cast("B44D", ~seconds=10.0, ()))->ignore
      switch end {
      | None => test.next(Driver.wire({"kind": "sourceLost", "elapsedMs": 10000.0}))->ignore
      | Some(line) => test.log(10000.0, line)->ignore
      }
      equal(test.tick(14000.0).alerts, [])
    })
  },
)

[19.0, 24.0]->Array.forEach(job =>
  check(
    "r11s",
    `assigns meteor wild charges for job ${Driver.text(job)} and cleans up personal meteors`,
    () => {
      let test = driver(~options=dict{}, ~job, ())
      test.log(100.0, marker("020D", ()))->ignore
      partial(
        test.tick(200.0).alerts,
        [{"messageKey": job == 19.0 ? "wildChargeFront" : "wildChargeBehindTank"}],
      )
      test.log(300.0, marker("00F4", ()))->ignore
      test.log(400.0, marker("020D", ()))->ignore
      equal(test.tick(500.0).alerts, [])
      let hit = action("B435")->String.split("|")
      hit->Array.setUnsafe(3, "Comet")
      hit->Array.setUnsafe(6, "10FF0001")
      test.log(600.0, hit->Array.join("|"))->ignore
      test.log(700.0, marker("020D", ()))->ignore
      partial(
        test.tick(800.0).alerts,
        [{"messageKey": job == 19.0 ? "tetherBusters" : "wildChargeBehindMeteor"}],
      )
    },
  )
)

["en", "ko"]->Array.forEach(language =>
  checkAsync("r11s", `keeps unknown Heartbreaker counts out of ${language} advice`, async () => {
    let test = driver()
    test.log(0.0, "260 104:1:1:1:1")->ignore
    let locale = await ContentRuntime.createI18n(language, registration.catalogs)
    for roundIndex in 1 to 4 {
      let count = Int.toFloat(roundIndex)
      let at = count *. 1000.0
      partial(
        test.log(at, cast("B45D", ())).alerts,
        [
          {
            "messageKey": "heartbreakerUnknown",
            "severity": "info",
            "dueMs": at,
            "durationMs": 3000.0,
          },
        ],
      )
      test.log(at +. 100.0, action("B452"))->ignore
    }
    equal(
      translatedMessage(locale, "heartbreakerUnknown", Some({language: language})),
      Some(language == "ko" ? "탑 밟기 => 쉐어" : "Get Tower => Stack"),
    )
    test.log(5000.0, wipe)->ignore
    partial(test.log(6000.0, cast("B45D", ())).alerts, [{"messageKey": "heartbreakerUnknown"}])
  })
)

[("cast", id => cast(id, ())), ("action", action)]->Array.forEach(((kind, signal)) =>
  check("r11s", `establishes Heartbreaker history from the Ecliptic ${kind}`, () => {
    let test = driver()
    test.log(100.0, signal("B452"))->ignore
    for roundIndex in 1 to 3 {
      let count = Int.toFloat(roundIndex)
      partial(
        test.log(count *. 1000.0, cast("B45D", ())).alerts,
        [{"messageKey": "heartbreaker", "values": {"count": count +. 4.0}}],
      )
      test.log(count *. 1000.0 +. 100.0, signal("B452"))->ignore
    }
    equal(test.log(4000.0, cast("B45D", ())).alerts, [])
    test.log(5000.0, wipe)->ignore
    test.log(5100.0, signal("B452"))->ignore
    partial(
      test.log(6000.0, cast("B45D", ())).alerts,
      [{"messageKey": "heartbreaker", "values": {"count": 5.0}}],
    )
  })
)

check("r11s", "counts heartbreaker stacks and resets all encounter state", () => {
  let test = driver()
  test.log(0.0, "260 104:1:0:1:1")->ignore
  test.log(10.0, "260 104:1:1:1:1")->ignore
  for roundIndex in 1 to 3 {
    let count = Int.toFloat(roundIndex)
    partial(
      test.log(count *. 1000.0, cast("B45D", ())).alerts,
      [{"messageKey": "heartbreaker", "values": {"count": count +. 4.0}}],
    )
  }
  equal(test.log(4000.0, cast("B45D", ())).alerts, [])
  test.log(5000.0, wipe)->ignore
  test.log(5010.0, "260 104:1:0:1:1")->ignore
  test.log(5020.0, "260 104:1:1:1:1")->ignore
  partial(test.log(6000.0, cast("B45D", ())).alerts, [{"values": {"count": 5.0}}])
})

[("ccw", "ns", "SW"), ("cw", "ew", "NW")]->Array.forEach(((tetherDirection, axis, direction)) =>
  check("r11s", `uses tether strategy ${tetherDirection} and fireball axis ${axis}`, () => {
    let test = driver(
      ~options=dict{
        "dt-raid-r11s.majesticMeteowrathTetherDir": tetherDirection,
        "dt-raid-r11s.twoWayFireballBaitDir": axis,
      },
      (),
    )
    test.log(100.0, cast("B452", ()))->ignore
    test.log(200.0, position("40000010", 120.0, 100.0, ()))->ignore
    partial(
      test.log(300.0, tether()).alerts,
      [{"messageKey": "stretchTether", "values": {"direction": direction}}],
    )
    partial(
      test.log(400.0, cast("B7BD", ())).alerts,
      [{"messageKey": "twoWayBehind", "values": {"axis": axis}}],
    )
    partial(test.log(500.0, cast("B45A", ())).alerts, [{"messageKey": "fourWayBehind"}])
    test.log(600.0, wipe)->ignore
    partial(test.log(700.0, cast("B7BD", ())).alerts, [{"messageKey": "twoWay"}])
    partial(test.log(800.0, cast("B45A", ())).alerts, [{"messageKey": "fourWay"}])
  })
)

check(
  "r11s",
  "requires four distinct ecliptic targets before calling an untethered player to the front",
  () => {
    let test = driver()
    test.log(100.0, cast("B452", ()))->ignore
    for roundIndex in 2 to 4 {
      let index = Int.toFloat(roundIndex)
      test.log(
        index *. 100.0,
        tether(~source="40000010", ~target=`10FF000${Driver.text(index)}`, ()),
      )->ignore
    }
    test.log(500.0, tether(~source="40000010", ~target="10FF0004", ~id="00F9", ()))->ignore
    partial(
      test.log(600.0, cast("B7BD", ())).alerts,
      [{"messageKey": "twoWay", "values": {"axis": "ew"}}],
    )
    partial(test.log(700.0, cast("B45A", ())).alerts, [{"messageKey": "fourWay"}])
    test.log(800.0, tether(~source="40000011", ~target="10FF0005", ()))->ignore
    test.log(900.0, action("B452"))->ignore
    test.log(1000.0, action("B43F"))->ignore
    partial(test.log(1100.0, cast("B7BD", ())).alerts, [{"messageKey": "twoWayFront"}])
    partial(test.log(1200.0, cast("B45A", ())).alerts, [{"messageKey": "fourWayFront"}])
    test.log(1300.0, tether(~source="40000012", ~target="10FF0006", ()))->ignore
    partial(test.log(1400.0, cast("B45A", ())).alerts, [{"messageKey": "fourWay"}])
    test.log(1500.0, tether())->ignore
    partial(test.log(1600.0, cast("B45A", ())).alerts, [{"messageKey": "fourWayBehind"}])
  },
)

check("r11s", "does not use arena split targets as ecliptic assignments", () => {
  let test = driver()
  test.log(100.0, cast("B43F", ()))->ignore
  test.log(200.0, tether())->ignore
  test.tick(300.0)->ignore
  test.log(350.0, action("B452"))->ignore
  partial(test.log(400.0, cast("B45A", ())).alerts, [{"messageKey": "fourWay"}])
  test.log(500.0, tether())->ignore
  test.log(600.0, cast("B452", ()))->ignore
  partial(test.log(700.0, cast("B45A", ())).alerts, [{"messageKey": "fourWayBehind"}])
})

check(
  "r11s",
  "keeps personal atomic impacts out of towers and selects opposite meteor corners",
  () => {
    let test = driver()
    test.log(100.0, extraCast("B453", 120.0, 80.0, ()))->ignore
    test.log(150.0, marker("001E", ()))->ignore
    partial(test.tick(200.0).alerts, [{"messageKey": "mammothNorthwestSoutheast"}])
    equal(test.log(300.0, cast("B456", ())).alerts, [])
    partial(driver().log(100.0, marker("0131", ())).alerts, [{"messageKey": "stackFive"}])
    let other = driver()
    other.log(100.0, extraCast("B453", 120.0, 120.0, ()))->ignore
    partial(other.tick(200.0).alerts, [{"messageKey": "mammothMiddle"}])
  },
)

@get external activeOptions: RuleTask.triggerContext => ContentOptions.active = "options"
@send external errorMatches: (Vitest.matcher, RegExp.t) => unit = "toThrow"

check("r11s", "validates strategy defaults and rejects invalid values", () => {
  equal(
    CombatSession.create(registration.encounter, None).triggerContext->activeOptions,
    {"majesticMeteowrathTetherDir": "cw", "twoWayFireballBaitDir": "ew"},
  )
  let invalid = () =>
    CombatSession.create(
      registration.encounter,
      Some({
        logLanguage: "en",
        options: dict{"dt-raid-r11s.majesticMeteowrathTetherDir": "invalid"},
      }),
    )
  Vitest.expect(invalid)->errorMatches(/Invalid/)
})

["en", "ko"]->Array.forEach(language =>
  checkAsync("r11s", `renders dynamic mechanics in ${language}`, async () => {
    let translator = await ContentRuntime.createI18n(language, registration.catalogs)
    let axis: option<ContentRuntime.messageOptions> = Some({
      values: dict{"axis": ContentRuntime.Text("ew")},
    })
    equal(
      translatedMessage(
        translator,
        "weaponOrder",
        Some({
          values: dict{
            "first": ContentRuntime.Text("protean"),
            "second": Text("stack"),
            "third": Text("healerGroups"),
          },
        }),
      ),
      Some(
        language == "en"
          ? "Protean => Stack Middle => Healer Groups"
          : "산개 => 중앙 쉐어 => 힐러 그룹 쉐어",
      ),
    )
    equal(
      translatedMessage(translator, "twoWayFront", axis),
      Some(
        language == "en"
          ? "East/West Line Stack, Be in Front"
          : "동/서 직선 쉐어, 앞에 있기",
      ),
    )
    equal(
      translatedMessage(translator, "twoWay", axis),
      Some(language == "en" ? "East/West Line Stack" : "동/서 직선 쉐어"),
    )
    equal(
      translated(translator, "fourWay", None),
      Some(language == "en" ? "Intercardinal Line Stack" : "대각선 쉐어"),
    )
  })
)
