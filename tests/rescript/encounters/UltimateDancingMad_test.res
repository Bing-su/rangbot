open EncounterTimelineScenario
let registration = registration("dt-ultimate-dancing-mad")
let dancingMad = registration
let kefka: Input.actor = {id: "40000001", name: "Kefka"}
let image: Input.actor = {id: "40000002", name: "Graven Image"}
let chaos: Input.actor = {id: "40000003", name: "Chaos"}
let exdeath: Input.actor = {id: "40000004", name: "Exdeath"}
let neoExdeath: Input.actor = {id: "40000005", name: "Neo Exdeath"}
let player: Input.actor = {id: "10000001", name: "Player"}
let director = data0 => `Director 21:80000000:80000027:${data0}:00:00:00`
let mark = (id, ~target=player, ()) =>
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
let tether = `Tether 23:${Driver.text(image.id)}:${Driver.text(image.name)}:${Driver.text(
    player.id,
  )}:${Driver.text(player.name)}:0000:0000:002D:00000000:0000:0000`
let truthTell = (boss: Input.actor, count) =>
  Input.gain("808", kefka, boss, Some(count), Some(9999.0))
let enter = (~options=dict{}, ~job=19.0, ()) => {
  let run = createDriver(dancingMad, "dmu", Some("en"), Some(options))
  run.next(Driver.wire(Input.zone(1.0, 0.0, "553")))->ignore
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
[("05", 0.0), ("0D", 200.0), ("06", 9400.0), ("0E", 9500.0)]->Array.forEach(((code, offset)) =>
  check("dancing-mad", `recovers the phase-two dialogue routes from ${Driver.text(code)}`, () => {
    let run = enter()
    run.log(1000.0, director(code))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p2/fight"),
    )
    partial(
      run.upcoming()
      ->Array.find(({id}) => id->String.includes("ultimate-embrace-3201"))
      ->Option.getOrThrow,
      {"remainingMs": 22700.0 -. offset},
    )
  })
)

check(
  "dancing-mad",
  "takes the distinct phase-two enrage cast instead of the nominal success jump",
  () => {
    let run = enter()
    run.log(1000.0, director("05"))->ignore
    run.log(183700.0, Input.cast("BAE1", kefka, None, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p2/enrage"),
    )
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p2/enrage/light-of-judgment-enrage-110050", "remainingMs": 5000.0},
    )
    run.tick(192000.0)->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p2/enrage"),
    )
  },
)

[
  ("early cast", "C3F7", "cast", 160000.0, 3000.0),
  ("hit at the nominal boundary", "C3F7", "action", 189800.0, 0.0),
]->Array.forEach(((route, id, kind, atMs, remainingMs)) =>
  check("dancing-mad", `selects Aero III Assault from the ${Driver.text(route)}`, () => {
    let run = enter()
    run.log(1000.0, director("05"))->ignore
    run.log(
      atMs,
      kind == "cast" ? Input.cast(id, kefka, None, None) : Input.action(id, kefka, None),
    )->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p3/interlude"),
    )
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p3/interlude/aero-iii-assault-6000", "remainingMs": remainingMs},
    )
  })
)

check(
  "dancing-mad",
  "keeps the source's timed phase-two jump if neither decisive cast is observed",
  () => {
    let run = enter()
    run.log(1000.0, director("05"))->ignore
    run.tick(185000.0)->ignore
    equal(
      run.upcoming(),
      someArray([
        someObject({"id": "p2/fight/aero-iii-assault-4862", "remainingMs": 4800.0}),
        someObject({"id": "p3/interlude/aero-iii-assault-6000", "remainingMs": 7800.0}),
      ]),
    )
    run.tick(189799.0)->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p2/fight"),
    )
    run.tick(189800.0)->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p3/interlude"),
    )
    partial(EncounterScenario.at(run.upcoming(), 0), {"remainingMs": 3000.0})
  },
)

[
  ("C61F", "Chaos", "chaos-enrage", 10000.0, 150000.0, 1.0),
  ("C61E", "Exdeath", "exdeath-enrage", 10000.0, 150000.0, 1.0),
  ("C259", "Chaos", "both-enrage", 5000.0, 309600.0, 2.0),
]->Array.forEach(((spell, boss, step, clock, castAt, size)) =>
  check(
    "dancing-mad",
    `selects ${Driver.text(step)} and admits the observed phase-four transition`,
    () => {
      let run = enter()
      run.log(1000.0, director("14"))->ignore
      run.log(castAt, Input.cast(spell, {id: "40000003", name: boss}, None, None))->ignore
      equal(
        timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("p3/" ++ Driver.text(step)),
      )
      equal(
        run.upcoming()->Array.map(({remainingMs}) => remainingMs),
        Array.fromInitializer(~length=Int.fromFloat(size), _ => clock),
      )
      run.log(castAt +. 3000.0, director("2E"))->ignore
      equal(
        timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("p4/fight"),
      )
    },
  )
)

check("dancing-mad", "corrects the phase-three clock with the black-hole spawn tether", () => {
  let run = enter()
  run.log(1000.0, director("14"))->ignore
  let remaining = () =>
    run.upcoming()
    ->Array.find(({id}) => id == "p3/fight/1-tether-7913")
    ->Option.map(row => row.remainingMs)
  run.log(157000.0, "272 110:400000AB:400000CD:0055:01")->ignore
  equal(remaining(), Some(2100.0))
  run.log(158000.0, "272 110:400000AB:400000CD:0054:01")->ignore
  equal(remaining(), Some(0.0))
})

[
  ("BD66", "5.00", "whiteHoleHeal", 3000.0, "white-hole-8844"),
  ("BB11", "4.00", "knockDownKeepMoving", 4000.0, "blizzard-iii-9270"),
]->Array.forEach(((ability, castTime, messageKey, durationMs, event)) =>
  check(
    "dancing-mad",
    `recovers from the Exdeath cast ${Driver.text(ability)} without an earlier phase anchor`,
    () => {
      let run = enter()
      let cast =
        Input.cast(ability, exdeath, None, None)->String.replace(
          ":1.50:",
          `:${Driver.text(castTime)}:`,
        )
      let frame = run.log(2000.0, cast)
      partial(frame.alerts, [{"dueMs": 2000.0, "messageKey": messageKey, "durationMs": durationMs}])
      equal(
        timelineFrame(frame)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("p3/fight"),
      )
      contains(
        run.upcoming(),
        someObject({
          "id": `p3/fight/${Driver.text(event)}`,
          "remainingMs": castTime->Float.fromString->Option.getOrThrow *. 1000.0,
        }),
      )
    },
  )
)

check(
  "dancing-mad",
  "keeps early centre moves in phase four and enters phase five from the correct centre move",
  () => {
    let run = enter()
    run.log(1000.0, director("2E"))->ignore
    run.log(16400.0, Input.action("C3FD", kefka, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p4/fight"),
    )
    run.log(18200.0, truthTell(neoExdeath, "462"))->ignore
    run.log(23300.0, truthTell(chaos, "45F"))->ignore
    run.log(27200.0, Input.gain("15A8", neoExdeath, player, Some("00"), Some(76.0)))->ignore
    run.log(32200.0, Input.gain("15AB", chaos, player, Some("00"), Some(56.0)))->ignore
    partial(
      run.log(91000.0, Input.cast("C24A", kefka, None, None)).alerts,
      [{"messageKey": "crossUpsurgePlan", "values": {"action": "spread"}, "durationMs": 7000.0}],
    )
    run.log(128600.0, Input.action("C3FD", kefka, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p5/fight"),
    )
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p5/fight/ultima-upsurge-13620", "remainingMs": 6400.0},
    )
    partial(
      run.log(130040.0, Input.cast("C24A", kefka, None, None)).alerts,
      [{"dueMs": 130040.0, "messageKey": "global.bigAoe", "durationMs": 3000.0}],
    )
  },
)

check("dancing-mad", "corrects the Fell Forces clock from a DPS hit alone", () => {
  let run = enter()
  let fellForces = () => run.upcoming()->Array.find(({id}) => id == "p5/fight/fell-forces-2-14094")
  run.log(1000.0, director("22"))->ignore
  run.tick(39999.0)->ignore
  equal(fellForces()->Option.map(row => row.remainingMs), Some(4301.0))
  run.log(40000.0, Input.action("C655", kefka, None))->ignore
  equal(fellForces()->Option.map(row => row.remainingMs), Some(3200.0))
})

check("dancing-mad", "uses the shared Kefka enrage clock from both phases", () => {
  let outcomes = [("00", 198000.0), ("2E", 126500.0)]->Array.map(((code, at)) => {
    let run = enter()
    run.log(1000.0, director(code))->ignore
    run.log(at, Input.cast("BABB", kefka, None, None))->ignore
    {
      "phase": timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      "first": EncounterScenario.at(run.upcoming(), 0),
    }
  })
  partial(
    outcomes,
    [
      Replay.raw({"phase": "enrage/kefka", "first": {"remainingMs": 5000.0}}),
      Replay.raw({"phase": "enrage/kefka", "first": {"remainingMs": 5000.0}}),
    ],
  )
})

check(
  "dancing-mad",
  "retains the original 100 ms delay and uses a statue placement received after the tether",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("BCF2", kefka, None, None))->ignore
    run.log(200.0, tether)->ignore
    run.log(250.0, `271 10F:${Driver.text(image.id)}:0:00:00:100:56:18.5`)->ignore
    equal(run.tick(299.0).alerts, [])
    partial(
      run.tick(300.0).alerts,
      [
        {
          "messageKey": "global.knockback",
          "dueMs": 300.0,
          "severity": "info",
          "durationMs": 7000.0,
        },
      ],
    )
  },
)

checkAsync(
  "dancing-mad",
  "inverts the fire mark for a feint and stops reusing used Mystery Magic tells",
  async () => {
    let run = enter()
    run.log(100.0, mark("02A1", ()))->ignore
    run.log(110.0, mark("02A4", ()))->ignore
    run.log(120.0, mark("007F", ()))->ignore
    let alert = EncounterScenario.at(
      run.log(200.0, Input.cast("BA94", kefka, None, None)).alerts,
      0,
    )
    partial(alert, {"messageKey": "magicIceFire", "values": {"fire": "stack", "ice": "avoid"}})
    let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
    equal(
      translatedMessage(ko, "magicIceFire", Some({values: ?renderValues(alert)})),
      Some("쉐어 + 예고 피하기"),
    )
    run.tick(400.0)->ignore
    equal(run.log(500.0, Input.cast("BA94", kefka, None, None)).alerts, [])
  },
)

check(
  "dancing-mad",
  "clears even a revised ice tell at the end of the 200ms Mystery Magic window",
  () => {
    let run = enter()
    run.log(100.0, mark("02A4", ()))->ignore
    run.log(110.0, mark("02A6", ()))->ignore
    let cast = Input.cast("BA94", kefka, None, None)
    partial(EncounterScenario.at(run.log(200.0, cast).alerts, 0), {"messageKey": "magicAvoidBoth"})
    run.log(399.0, mark("02A3", ()))->ignore
    run.tick(400.0)->ignore
    run.log(401.0, mark("02A6", ()))->ignore
    equal(run.log(500.0, cast).alerts, [])
  },
)

check(
  "dancing-mad",
  "removes a lost Double-trouble Trap before the original 3.9-second warning",
  () => {
    let run = enter()
    run.log(100.0, Input.gain("13D6", kefka, player, Some("00"), Some(5.0)))->ignore
    let other: Input.actor = {id: "10000002", name: "Other"}
    run.log(110.0, Input.gain("13D6", kefka, other, Some("00"), Some(5.0)))->ignore
    run.log(
      200.0,
      `StatusRemove 1E:13D6:Effect:0.00:${Driver.text(kefka.id)}:${Driver.text(
          kefka.name,
        )}:${Driver.text(other.id)}:${Driver.text(other.name)}:00:50000:50000`,
    )->ignore
    equal(run.tick(1199.0).alerts, [])
    partial(
      run.tick(1200.0).alerts,
      [{"messageKey": "trapSelf", "durationMs": 3900.0, "severity": "alert", "dueMs": 1200.0}],
    )
  },
)

check("dancing-mad", "counts unique Wave Cannon targets at the original deadline", () => {
  let run = enter()
  let raw = Input.action("BAA8", image, None)->String.split("|")
  let hit = id => {
    let fields = raw
    fields->Array.setUnsafe(6, id)
    fields->Array.setUnsafe(7, "Cannon Target")
    fields->Array.join("|")
  }
  run.log(200.0, hit("10000002"))->ignore
  run.log(210.0, hit("10000002"))->ignore
  run.log(220.0, hit("10000003"))->ignore
  run.log(230.0, hit("10000004"))->ignore
  run.log(240.0, hit("10000005"))->ignore
  equal(run.tick(299.0).alerts, [])
  partial(run.tick(300.0).alerts, [{"messageKey": "global.getTowers", "dueMs": 300.0}])
})

check("dancing-mad", "keeps a general tower call when Wave Cannon targets are missing", () => {
  let run = enter()
  run.log(200.0, Input.action("BAA8", image, None))->ignore
  partial(run.tick(300.0).alerts, [{"messageKey": "waveCannonCheckTowers"}])
})

[
  ("none", "portentPair", "Down => Right Portent", "아래 => 오른쪽 화살표"),
  ("clockwise", "portentPlan", "NE => Move W", "북동 => 서 방향으로 이동"),
  (
    "filipino",
    "portentPlanInside",
    "SE Inside => Move S",
    "남동 안쪽 => 남 방향으로 이동",
  ),
]->Array.forEach(((strategy, key, en, ko)) =>
  checkAsync(
    "dancing-mad",
    `orders the two Tele-Portent effects with the ${Driver.text(strategy)} strategy`,
    async () => {
      let run = enter(~options=dict{"dt-ultimate-dancing-mad.teleportent": strategy}, ())
      equal(run.log(100.0, Input.gain("130E", kefka, player, Some("00"), Some(10.0))).alerts, [])
      let alert = EncounterScenario.at(
        run.log(110.0, Input.gain("13D8", kefka, player, Some("00"), Some(7.0))).alerts,
        0,
      )
      partial(alert, {"messageKey": key, "durationMs": 7000.0, "dueMs": 110.0})
      let _ = await Promise.all(
        [("en", en), ("ko", ko)]->Array.map(
          async ((language, expected)) => {
            let i18n = await ContentRuntime.createI18n(language, dancingMad.catalogs)
            equal(
              translatedMessage(i18n, key, Some({values: ?renderValues(alert)})),
              Some(expected),
            )
          },
        ),
      )
      equal(run.log(120.0, Input.gain("13D8", kefka, player, Some("00"), Some(7.0))).alerts, [])
      let remove = id =>
        `StatusRemove 1E:${id}:Effect:0.00:${Driver.text(kefka.id)}:${Driver.text(
            kefka.name,
          )}:${Driver.text(player.id)}:${Driver.text(player.name)}:00:50000:50000`
      partial(
        run.log(7110.0, remove("13D8")).alerts,
        [{"messageKey": "portentMoveAway", "durationMs": 3000.0, "dueMs": 7110.0}],
      )
      equal(run.log(10100.0, remove("130E")).alerts, [])
    },
  )
)

checkAsync(
  "dancing-mad",
  "recovers the ice-only tether plan when the Graven Image cast was missed",
  async () => {
    let run = enter()
    run.log(100.0, mark("02A3", ()))->ignore
    run.log(200.0, tether)->ignore
    run.log(250.0, `271 10F:${Driver.text(image.id)}:0:00:00:126:41.5:7`)->ignore
    let alert = EncounterScenario.at(
      run.log(400.0, Input.cast("BA95", kefka, None, None)).alerts,
      0,
    )
    partial(
      alert,
      {"messageKey": "magicIcePuddlesMove", "values": {"ice": "inCone", "movement": "spread"}},
    )
    let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
    equal(
      translatedMessage(ko, "magicIcePuddlesMove", Some({values: ?renderValues(alert)})),
      Some("부채꼴 안으로 + 장판 유도 => 산개"),
    )
    equal(run.tick(2199.0).alerts, [])
    partial(
      run.tick(2200.0).alerts,
      [
        {
          "messageKey": "imagePuddleSpread",
          "severity": "info",
          "durationMs": 6000.0,
          "dueMs": 2200.0,
        },
      ],
    )
  },
)

check("dancing-mad", "keeps both third-image tether warnings at their source deadlines", () => {
  let run = enter()
  [100.0, 200.0, 300.0]->Array.forEach(time => {
    run.log(time, Input.cast("BCF2", kefka, None, None))->ignore
  })
  run.log(400.0, tether)->ignore
  run.log(450.0, `271 10F:${Driver.text(image.id)}:0:00:00:107:0:0`)->ignore
  equal(run.tick(499.0).alerts, [])
  partial(
    run.tick(500.0).alerts,
    [{"messageKey": "imageSleepTether", "severity": "info", "durationMs": 5500.0, "dueMs": 500.0}],
  )
  equal(run.tick(5999.0).alerts, [])
  partial(
    run.tick(6000.0).alerts,
    [
      {
        "messageKey": "imageSleepTether",
        "severity": "alert",
        "durationMs": 4000.0,
        "dueMs": 6000.0,
      },
    ],
  )
})

let towerAnimation = id => `273 111:${id}:019D:40:80:0:0`
check("dancing-mad", "only infers tower order in the early Wave Cannon window", () => {
  let run = enter()
  equal(run.log(100.0, towerAnimation("40000009")).alerts, [])
  run.log(35100.0, Input.action("BAA9", image, None))->ignore
  partial(run.log(37500.0, towerAnimation("40000010")).alerts, [{"messageKey": "waveCannonSpread"}])
  partial(run.log(95100.0, towerAnimation("4000000E")).alerts, [{"messageKey": "imageTowerEast"}])
  partial(run.log(110000.0, towerAnimation("4000000B")).alerts, [{"messageKey": "imageTowerWest"}])
})

check("dancing-mad", "recognizes a blue tower without Pulse Wave and warns only once", () => {
  let run = enter()
  run.log(37500.0, "261 105:Add:40000008:BNpcID:1EBFBB")->ignore
  partial(
    run.log(37510.0, towerAnimation("40000008")).alerts,
    [{"messageKey": "waveCannonSpread", "dueMs": 37510.0}],
  )
  equal(run.log(37520.0, towerAnimation("40000008")).alerts, [])
})

checkAsync(
  "dancing-mad",
  "recovers a late gaze from its raw actor type and includes it in Mystery Magic",
  async () => {
    let run = enter()
    run.log(176100.0, "261 105:Add:40000008:BNpcID:1EBFBE")->ignore
    partial(
      run.log(176400.0, towerAnimation("40000008")).alerts,
      [{"messageKey": "imageGazeLater.away", "severity": "info", "durationMs": 4700.0}],
    )
    run.log(177100.0, mark("02A2", ()))->ignore
    run.log(177200.0, mark("02A5", ()))->ignore
    run.log(177300.0, mark("007F", ()))->ignore
    let alert = EncounterScenario.at(
      run.log(181000.0, Input.cast("BA94", kefka, None, None)).alerts,
      0,
    )
    partial(
      alert,
      {
        "messageKey": "magicFireThunderGaze",
        "values": {"fire": "spread", "thunder": "inLine", "gaze": "away"},
      },
    )
    let en = await ContentRuntime.createI18n("en", dancingMad.catalogs)
    equal(
      translatedMessage(en, "magicFireThunderGaze", Some({values: ?renderValues(alert)})),
      Some("Spread + In Line + Look Away from Statue"),
    )
  },
)

checkAsync(
  "dancing-mad",
  "uses the first three Trine spawns and the separate center facing for Wings",
  async () => {
    let run = enter()
    run.log(1000.0, director("05"))->ignore
    run.log(155900.0, Input.action("BADF", kefka, None))->ignore
    run.log(156300.0, "261 105:Add:40000004:BNpcID:1EBFB3:PosX:88.45:PosY:90")->ignore
    run.log(156350.0, "261 105:Add:40000005:BNpcID:1EBFB2:PosX:97.11:PosY:115")->ignore
    let preview = EncounterScenario.at(
      run.log(156400.0, "261 105:Add:40000006:BNpcID:1EBFB2:PosX:102.89:PosY:85").alerts,
      0,
    )
    let positions = {"firstDir": "N", "secondDir": "S", "thirdDir": "NW"}
    partial(
      preview,
      {"messageKey": "trinesLater", "durationMs": 12000.0, "dueMs": 156400.0, "values": positions},
    )
    run.log(160400.0, "261 105:Add:40000007:BNpcID:1EBFB2:PosX:100:PosY:100")->ignore
    let wings = EncounterScenario.at(
      run.log(168800.0, Input.cast("C487", kefka, None, None)).alerts,
      0,
    )
    partial(
      wings,
      {
        "messageKey": "wingsWithTrines",
        "values": {"firstDir": "N", "secondDir": "S", "thirdDir": "NW", "wings": "east"},
      },
    )
    let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
    equal(
      translatedMessage(ko, "wingsWithTrines", Some({values: ?renderValues(wings)})),
      Some("북/남/북서 + 가까이/멀리 있기 + 동쪽 트라인"),
    )
  },
)

check(
  "dancing-mad",
  "does not present later Trines as the first pattern after mid-fight entry",
  () => {
    let run = enter()
    run.log(1000.0, director("05"))->ignore
    run.log(160000.0, "261 105:Add:40000004:BNpcID:1EBFB2:PosX:85.57:PosY:105")->ignore
    run.log(160100.0, "261 105:Add:40000005:BNpcID:1EBFB2:PosX:114.43:PosY:95")->ignore
    equal(run.log(160200.0, "261 105:Add:40000006:BNpcID:1EBFB3:PosX:100:PosY:100").alerts, [])
    partial(
      run.log(168800.0, Input.cast("C487", kefka, None, None)).alerts,
      [{"messageKey": "wings.west"}],
    )
  },
)

let pathParty: array<Input.actor> = Array.fromInitializer(~length=8, ordinal => {
  let index = Int.toFloat(ordinal)

  (
    {
      id: hex(268435457.0 +. index)->String.toUpperCase,
      name: index == 0.0 ? player.name : `Party ${Driver.text(index +. 1.0)}`,
    }: Input.actor
  )
})
let pathImpacts = (run: Driver.driver, impacts) => {
  impacts->Array.forEach(at => {
    run.log(at, Input.action("BABE", kefka, None))->ignore
  })
}
checkAsync(
  "dancing-mad",
  "gathers the first party marks before giving the original 100 ms tower warning",
  async () => {
    let run = enter()
    run.log(1000.0, Input.action("BABC", kefka, None))->ignore
    run.log(11900.0, mark("02CD", ()))->ignore
    run.log(11970.0, mark("02CB", ~target={id: "10000002", name: "Partner"}, ()))->ignore
    equal(run.tick(11999.0).alerts, [])
    let alert = EncounterScenario.at(run.tick(12000.0).alerts, 0)
    partial(
      alert,
      {
        "messageKey": "firstPathPartners",
        "values": {"marker": "cone", "players": "Partner"},
        "severity": "info",
        "durationMs": 9000.0,
        "dueMs": 12000.0,
      },
    )
    let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
    equal(
      translatedMessage(ko, "firstPathPartners", Some({values: ?renderValues(alert)})),
      Some("1: 나에게 부채꼴 + Partner에게 쉐어"),
    )
  },
)

check(
  "dancing-mad",
  "continues the Path of Light sequence across a missed and a duplicated tower impact",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("BABC", kefka, None))->ignore
    pathParty->Array.forEachWithIndex((target, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(10000.0 +. index, mark("02CD", ~target, ()))->ignore
    })
    run.log(14800.0, Input.action("BAC1", kefka, None))->ignore
    run.log(14900.0, mark("02CC", ()))->ignore
    partial(
      run.tick(15000.0).alerts,
      [
        {
          "messageKey": "pathEvenMarker",
          "values": {"round": 2.0, "marker": "spread"},
          "dueMs": 15000.0,
        },
      ],
    )
    run.log(23530.0, Input.action("BAD2", kefka, None))->ignore
    run.log(24210.0, Input.action("BABE", kefka, None))->ignore
    run.log(24280.0, Input.action("BABE", kefka, None))->ignore
    run.log(
      24400.0,
      `StatusRemove 1E:13DB:Spell's Trouble:0.00:${Driver.text(kefka.id)}:${Driver.text(
          kefka.name,
        )}:${Driver.text(player.id)}:${Driver.text(player.name)}:00:50000:50000`,
    )->ignore
    run.log(24500.0, mark("02CB", ~target={id: "10000002", name: "Partner"}, ()))->ignore
    equal(run.tick(25229.0).alerts, [])
    partial(
      run.tick(25230.0).alerts,
      [
        {
          "messageKey": "pathBaitMarker",
          "values": {"time": "future", "marker": "unmarked"},
          "dueMs": 25230.0,
        },
      ],
    )
    partial(
      run.log(29800.0, Input.cast("BADC", kefka, None, None)).alerts,
      [{"messageKey": "pathOddMarker", "values": {"round": 3.0, "marker": "unmarked"}}],
    )
  },
)

[12099.0, 16301.0]->Array.forEach(at =>
  check(
    "dancing-mad",
    `counts a first Path of Light impact at ${Driver.text(at)} ms before the next mark`,
    () => {
      let run = enter()
      run.log(1000.0, Input.action("BABC", kefka, None))->ignore
      let firstMarkAt = at -. 1000.0
      run.log(firstMarkAt, mark("02CD", ()))->ignore
      partial(
        run.tick(firstMarkAt +. 100.0).alerts,
        [{"messageKey": "pathOddMarker", "values": {"round": 1.0, "marker": "cone"}}],
      )
      run.log(at, Input.action("BABE", kefka, None))->ignore
      run.log(at +. 500.0, mark("02CC", ()))->ignore
      partial(
        run.tick(at +. 600.0).alerts,
        [{"messageKey": "pathEvenMarker", "values": {"round": 2.0, "marker": "spread"}}],
      )
    },
  )
)

[(24.0, "pathThirdStackSide"), (19.0, "pathOddStacks")]->Array.forEach(((job, key)) =>
  check(
    "dancing-mad",
    `uses the generic third-tower stack priority allowed by job ${Driver.text(
        job,
      )} and observed marks`,
    () => {
      let run = enter(~options=dict{}, ~job, ())
      run.log(1000.0, Input.action("BABC", kefka, None))->ignore
      run.log(14200.0, Input.action("BABE", kefka, None))->ignore
      run.log(24210.0, Input.action("BABE", kefka, None))->ignore
      run.log(24500.0, mark("02CB", ()))->ignore
      run.log(24510.0, mark("02CB", ~target={id: "10000002", name: "Partner"}, ()))->ignore
      partial(run.log(29800.0, Input.cast("BADC", kefka, None, None)).alerts, [{"messageKey": key}])
    },
  )
)

check(
  "dancing-mad",
  "previews tower eight even without a new mark and distinguishes the final Future followup",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("BABC", kefka, None))->ignore
    pathImpacts(run, [14200.0, 24100.0, 35100.0, 45100.0, 56200.0, 66200.0, 77100.0])->ignore
    run.log(78100.0, Input.action("BAC1", kefka, None))->ignore
    partial(
      run.tick(78200.0).alerts,
      [{"messageKey": "pathEvenBait", "values": {"round": 8.0}, "dueMs": 78200.0}],
    )
    run.log(86500.0, Input.action("BAD2", kefka, None))->ignore
    run.log(87200.0, Input.action("BABE", kefka, None))->ignore
    equal(run.tick(88199.0).alerts, [])
    partial(run.tick(88200.0).alerts, [{"messageKey": "pathFinal.future", "dueMs": 88200.0}])
    partial(
      run.log(93200.0, Input.cast("BADC", kefka, None, None)).alerts,
      [{"messageKey": "global.getBehind"}],
    )
  },
)

check(
  "dancing-mad",
  "keeps a personal mark and generic bait guidance when joining after the Forsaken anchor",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("BABE", kefka, None))->ignore
    run.log(1200.0, mark("02CC", ()))->ignore
    partial(
      run.tick(1300.0).alerts,
      [{"messageKey": "pathPersonalMarker", "values": {"marker": "spread"}}],
    )
    run.log(3000.0, Input.action("BAD3", kefka, None))->ignore
    partial(run.tick(4700.0).alerts, [{"messageKey": "pathPrepareBait"}])
    equal(run.log(8500.0, Input.cast("BADD", kefka, None, None)).alerts, [])
  },
)

let openPathStrategy = (strategy, group, ~job=24.0, ()) => {
  let run = enter(~options=dict{"dt-ultimate-dancing-mad.forsaken": strategy}, ~job, ())
  run.log(1000.0, Input.action("BABC", kefka, None))->ignore
  pathParty->Array.forEachWithIndex((target, ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(10000.0 +. index, mark("02CD", ~target, ()))->ignore
  })
  pathImpacts(run, [14200.0])->ignore
  let secondGroup =
    group == "A" ? pathParty->Array.slice(~start=0, ~end=4) : pathParty->Array.slice(~start=4)
  secondGroup->Array.forEachWithIndex((target, ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(14800.0 +. index, mark(index < 2.0 ? "02CD" : "02CC", ~target, ()))->ignore
  })
  run
}
[
  ("kroxy-rinon", "A", [2.0, 3.0, 8.0]),
  ("kroxy-rinon", "B", [4.0, 5.0, 6.0, 7.0]),
  ("abba", "A", [4.0, 5.0, 8.0]),
  ("abba", "B", [2.0, 3.0, 6.0, 7.0]),
  ("bowtie", "A", [2.0, 3.0, 4.0]),
  ("bowtie", "B", [5.0, 6.0, 7.0, 8.0]),
]->Array.forEach(((strategy, group, soak)) =>
  check(
    "dancing-mad",
    `follows the ${Driver.text(strategy)} tower and bait orders for group ${Driver.text(group)}`,
    () => {
      let run = openPathStrategy(strategy, group, ())
      let alerts = [EncounterScenario.at(run.tick(14900.0).alerts, 0)]
      let pairs = [
        (24100.0, 29800.0, 35100.0, Some(36200.0)),
        (45100.0, 50900.0, 56200.0, Some(57400.0)),
        (66200.0, 71900.0, 77100.0, None),
      ]
      pairs->Array.forEach(
        ((evenImpact, followup, oddImpact, nextMark)) => {
          pathImpacts(run, [evenImpact])->ignore
          alerts
          ->Array.push(
            EncounterScenario.at(
              run.log(followup, Input.cast("BADC", kefka, None, None)).alerts,
              0,
            ),
          )
          ->ignore
          pathImpacts(run, [oddImpact])->ignore
          nextMark->Option.forEach(
            evenAt => {
              run.log(evenAt, mark("02CD", ()))->ignore
              alerts->Array.push(EncounterScenario.at(run.tick(evenAt +. 100.0).alerts, 0))->ignore
            },
          )
        },
      )
      run.log(78100.0, Input.action("BAC1", kefka, None))->ignore
      alerts->Array.push(EncounterScenario.at(run.tick(78200.0).alerts, 0))->ignore
      let assignedTowers = []
      alerts->Array.forEachWithIndex(
        (alert: SessionFrame.alert, ordinal) => {
          let move = renderValues(alert)->Option.flatMap(values => values->Dict.get("move"))
          if (
            alert.messageKey == "strategyTower" ||
            alert.messageKey == "strategyPartner" ||
            move == Some(ContentRuntime.Text("spreadLeft")) ||
            move == Some(ContentRuntime.Text("spreadRight"))
          ) {
            assignedTowers->Array.push(Int.toFloat(ordinal + 2))->ignore
          }
        },
      )
      equal(assignedTowers, soak)
      equal(
        alerts->Array.map(
          alert => renderValues(alert)->Option.flatMap(values => values->Dict.get("round")),
        ),
        [2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]->Array.map(round => Some(ContentRuntime.Number(round))),
      )
    },
  )
)

checkAsync(
  "dancing-mad",
  "names the observed same-mark Bowtie partner at the original preview deadline",
  async () => {
    let run = openPathStrategy("bowtie", "A", ())
    equal(run.tick(14899.0).alerts, [])
    let alert = EncounterScenario.at(run.tick(14900.0).alerts, 0)
    partial(
      alert,
      {
        "messageKey": "strategyPartner",
        "values": {"round": 2.0, "marker": "cone", "side": "left", "player": "Party 2"},
        "severity": "info",
        "durationMs": 9000.0,
      },
    )
    let translations = await Promise.all(
      ["en", "ko"]->Array.map(async language => {
        let i18n = await ContentRuntime.createI18n(language, dancingMad.catalogs)
        translatedMessage(i18n, "strategyPartner", Some({values: ?renderValues(alert)}))
      }),
    )
    equal(
      translations,
      [
        Some("2: Left Tower + Bait Cone from Party 2 + Out of Hitbox"),
        Some("2: 왼쪽 탑 + Party 2의 부채꼴 유도 + 히트박스 밖으로"),
      ],
    )
  },
)

[
  (
    "kroxy-rinon",
    "strategyBaitTower",
    Replay.raw({"time": "future", "marker": "cone", "side": "left"}),
  ),
  ("abba", "strategyBaitMovement", Replay.raw({"time": "future", "move": "leftStack"})),
]->Array.forEach(((strategy, key, values)) =>
  check(
    "dancing-mad",
    `carries the ${Driver.text(strategy)} followup through the 1.7-second Future bait warning`,
    () => {
      let run = openPathStrategy(strategy, "A", ~job=19.0, ())
      run.log(23530.0, Input.action("BAD2", kefka, None))->ignore
      run.log(24210.0, Input.action("BABE", kefka, None))->ignore
      equal(run.tick(25229.0).alerts, [])
      partial(run.tick(25230.0).alerts, [{"messageKey": key, "dueMs": 25230.0, "values": values}])
    },
  )
)

[("bowtie", 19.0, true), ("bowtie", 24.0, false), ("kroxy-rinon", 19.0, false)]->Array.forEach(((
  strategy,
  job,
  casts,
)) =>
  check(
    "dancing-mad",
    `limits the cast-end tank LB warning to Bowtie tanks (${Driver.text(
        strategy,
      )}, job ${Driver.text(job)})`,
    () => {
      let run = openPathStrategy(strategy, "B", ~job, ())
      pathImpacts(run, [24100.0, 35100.0, 45100.0, 56200.0])->ignore
      run.log(65200.0, Input.cast("BAD2", kefka, None, None))->ignore
      pathImpacts(run, [66200.0])->ignore
      equal(run.tick(68600.0).alerts, [])
      pathImpacts(run, [77100.0])->ignore
      run.log(
        80300.0,
        Input.cast("BAD3", kefka, None, None)->String.replace(":1.50:", ":6.40:"),
      )->ignore
      equal(run.tick(83699.0).alerts, [])
      partial(
        run.tick(83700.0).alerts,
        casts ? [{"messageKey": "tankLimitBreak", "severity": "alarm", "dueMs": 83700.0}] : [],
      )
    },
  )
)

check(
  "dancing-mad",
  "keeps general tower guidance when the chosen strategy's group is unresolved",
  () => {
    let run = enter(~options=dict{"dt-ultimate-dancing-mad.forsaken": "abba"}, ())
    run.log(1000.0, Input.action("BABC", kefka, None))->ignore
    pathImpacts(run, [14200.0])->ignore
    run.log(14800.0, mark("02CC", ()))->ignore
    partial(
      run.tick(14900.0).alerts,
      [{"messageKey": "pathEvenMarker", "values": {"round": 2.0, "marker": "spread"}}],
    )
  },
)

check(
  "dancing-mad",
  "asks a confirmed soaker to check their assignment when the new mark is missing",
  () => {
    let run = openPathStrategy("bowtie", "A", ())
    pathImpacts(run, [24100.0, 35100.0])->ignore
    run.log(
      36100.0,
      `StatusRemove 1E:13DB:Spell's Trouble:0.00:${Driver.text(kefka.id)}:${Driver.text(
          kefka.name,
        )}:${Driver.text(player.id)}:${Driver.text(player.name)}:00:50000:50000`,
    )->ignore
    run.log(36200.0, mark("02CD", ~target={id: "10000002", name: "Party 2"}, ()))->ignore
    partial(
      run.tick(36300.0).alerts,
      [{"messageKey": "strategyMovement", "values": {"round": 4.0, "move": "checkTower"}}],
    )
  },
)

let otherElementPlayer: Input.actor = {id: "10000002", name: "Partner"}
let removeWind = id =>
  `StatusRemove 1E:${id}:Wind:0.00:${Driver.text(chaos.id)}:${Driver.text(
      chaos.name,
    )}:${Driver.text(player.id)}:${Driver.text(player.name)}:00:50000:50000`
let openBowels = (strategy, ~job=19.0, ~early="fire", ()) => {
  let run = enter(~options=dict{"dt-ultimate-dancing-mad.boa": strategy}, ~job, ())
  run.log(1000.0, director("14"))->ignore
  run.log(1200.0, Input.gain("1062", chaos, player, Some("00"), Some(9999.0)))->ignore
  run.log(1400.0, Input.cast("BAF2", chaos, None, None))->ignore
  run.log(1480.0, "261 105:Add:4000000A:BNpcID:1EC03C:PosX:85:PosY:85")->ignore
  run.log(1490.0, "261 105:Add:4000000B:BNpcID:1EC03A:PosX:115:PosY:85")->ignore
  run.log(1500.0, "261 105:Add:4000000C:BNpcID:1EC03B:PosX:85:PosY:115")->ignore
  run.log(1510.0, Input.gain("642", chaos, player, Some("00"), Some(68.0)))->ignore
  run.log(
    1515.0,
    Input.gain("640", chaos, player, Some("00"), Some(early == "fire" ? 19.0 : 46.0)),
  )->ignore
  run.log(
    1520.0,
    Input.gain("641", chaos, otherElementPlayer, Some("00"), Some(early == "water" ? 19.0 : 46.0)),
  )->ignore
  run
}
checkAsync(
  "dancing-mad",
  "moves the SG3K Exdeath tank to the long crystal and then calls their own short bait",
  async () => {
    let run = openBowels("sg3k", ())
    partial(
      run.tick(1610.0).alerts,
      [
        {
          "messageKey": "boaShortElementWind",
          "values": {"short": "fire", "element": "fire", "wind": "head"},
          "durationMs": 14900.0,
          "dueMs": 1610.0,
        },
      ],
    )
    equal(run.tick(4479.0).alerts, [])
    let preview = EncounterScenario.at(run.tick(4480.0).alerts, 0)
    partial(
      preview,
      {
        "messageKey": "boaTankExdeath",
        "durationMs": 16000.0,
        "dueMs": 4480.0,
        "values": {"long": "water", "longDir": "SW", "action": "bait", "dir": "NE", "side": "in"},
      },
    )
    let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
    equal(
      translatedMessage(ko, "boaTankExdeath", Some({values: ?renderValues(preview)})),
      Some("엑스데스를 물 남서 방향으로 이동 => 불 북동 안쪽 유도"),
    )
    equal(run.tick(16514.0).alerts, [])
    partial(
      run.tick(16515.0).alerts,
      [
        {
          "messageKey": "boaResolve",
          "severity": "alert",
          "dueMs": 16515.0,
          "values": {"action": "bait", "next": "middle", "element": "fire"},
        },
      ],
    )
  },
)

checkAsync(
  "dancing-mad",
  "gives ranged LB3 baits for both crystals and follows the role-specific wind route",
  async () => {
    let run = openBowels("lb3", ~job=23.0, ~early="water", ())
    run.tick(1610.0)->ignore
    partial(
      run.tick(4480.0).alerts,
      [
        {
          "messageKey": "boaCrystalPlan",
          "values": {"action": "bait", "element": "water", "dir": "SW", "side": "out"},
        },
      ],
    )
    let first = EncounterScenario.at(run.tick(16520.0).alerts, 0)
    partial(
      first,
      {
        "messageKey": "boaResolve",
        "severity": "alert",
        "dueMs": 16520.0,
        "values": {
          "action": "bait",
          "element": "water",
          "next": "bait",
          "nextElement": "fire",
          "nextDir": "NE",
        },
      },
    )
    let en = await ContentRuntime.createI18n("en", dancingMad.catalogs)
    equal(
      translatedMessage(en, "boaResolve", Some({values: ?renderValues(first)})),
      Some("Bait Water SW Out => Bait Fire NE Out"),
    )
    partial(
      run.log(20520.0, Input.action("BAF6", chaos, None)).alerts,
      [
        {
          "messageKey": "boaLongWindLater",
          "durationMs": 27000.0,
          "values": {"long": "fire", "longDir": "NE", "windDir": "NW"},
        },
      ],
    )
    run.log(42000.0, Input.action("BAFF", chaos, None))->ignore
    run.tick(43515.0)->ignore
    partial(
      run.log(47515.0, Input.action("BAF3", chaos, None)).alerts,
      [{"messageKey": "boaKnockbackLater", "values": {"dir": "NE"}}],
    )
  },
)

checkAsync(
  "dancing-mad",
  "uses the observed water DPS and facing for the SG3K short-water route",
  async () => {
    let run = openBowels("sg3k", ~job=22.0, ~early="water", ())
    run.log(
      1521.0,
      "AddCombatant 03:10000002:Partner:17:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0",
    )->ignore
    run.tick(4480.0)->ignore
    let alert = EncounterScenario.at(run.tick(16520.0).alerts, 0)
    partial(
      alert,
      {
        "messageKey": "boaResolve",
        "severity": "info",
        "values": {
          "action": "middleNear",
          "waterPlayer": "Partner",
          "next": "knockbackFacing",
          "nextDir": "NE",
          "facingDir": "SW",
          "facing": "head",
        },
      },
    )
    let en = await ContentRuntime.createI18n("en", dancingMad.catalogs)
    equal(
      translatedMessage(en, "boaResolve", Some({values: ?renderValues(alert)})),
      Some("Get Middle Near Partner => Knockback to NE · Face Away from SW"),
    )
  },
)

check(
  "dancing-mad",
  "keeps the generic party debuff calls when the crystal strategy is disabled",
  () => {
    let run = openBowels("none", ())
    run.tick(1610.0)->ignore
    partial(
      run.tick(4480.0).alerts,
      [
        {
          "messageKey": "boaCrystals",
          "values": {"shortDir": "NE", "longDir": "SW", "windDir": "NW"},
        },
      ],
    )
    partial(
      run.tick(16515.0).alerts,
      [
        {
          "messageKey": "boaGenericResolution",
          "values": {"element": "fire", "targets": "you"},
          "severity": "alert",
        },
      ],
    )
    partial(
      run.tick(43520.0).alerts,
      [
        {
          "messageKey": "boaGenericResolution",
          "values": {"element": "water", "players": "Partner"},
          "severity": "info",
        },
      ],
    )
  },
)

check(
  "dancing-mad",
  "clears only the matching wind and warns an LB3 tank two seconds before Vacuum Wave ends",
  () => {
    let run = openBowels("lb3", ())
    run.log(69000.0, removeWind("643"))->ignore
    let cast = Input.cast("BB13", exdeath, None, None)->String.replace(":1.50:", ":7.70:")
    partial(
      run.log(70000.0, cast).alerts,
      [
        {
          "messageKey": "boaVacuumWave",
          "durationMs": 8500.0,
          "values": {"vacuumFacing": "head", "dir": "SE"},
        },
      ],
    )
    equal(run.tick(75699.0).alerts, [])
    partial(
      run.tick(75700.0).alerts,
      [{"messageKey": "tankLimitBreak", "severity": "alarm", "dueMs": 75700.0}],
    )
    run.log(78000.0, removeWind("642"))->ignore
    partial(
      run.log(80000.0, cast).alerts,
      [{"messageKey": "boaVacuumWave", "values": {"vacuumFacing": "none", "dir": "SE"}}],
    )
  },
)

check(
  "dancing-mad",
  "shows the observed wind but leaves short element unidentified without its evidence",
  () => {
    let run = enter()
    run.log(1000.0, Input.cast("BAF2", chaos, None, None))->ignore
    run.log(1100.0, Input.gain("643", chaos, player, Some("00"), Some(68.0)))->ignore
    partial(
      run.tick(1200.0).alerts,
      [{"messageKey": "boaPersonalWind", "dueMs": 1200.0, "values": {"wind": "tail"}}],
    )
  },
)

check("dancing-mad", "keeps the SG3K preview general when elemental packets may be missing", () => {
  let run = enter()
  run.log(1000.0, Input.cast("BAF2", chaos, None, None))->ignore
  run.log(1100.0, "261 105:Add:4000000A:BNpcID:1EC03C:PosX:85:PosY:85")->ignore
  run.log(1200.0, Input.gain("640", chaos, otherElementPlayer, Some("00"), Some(19.0)))->ignore
  partial(run.tick(4100.0).alerts, [{"messageKey": "boaCrystals"}])
  partial(
    run.tick(16200.0).alerts,
    [{"messageKey": "boaGenericResolution", "values": {"targets": "others", "players": "Partner"}}],
  )
})

check("dancing-mad", "uses the first personal Thunder III hit to announce the swap once", () => {
  let run = enter()
  partial(
    run.log(1000.0, Input.cast("BB09", exdeath, None, None)).alerts,
    [{"messageKey": "thunderCleaveSwap", "severity": "alert"}],
  )
  let target = Input.action("BB09", exdeath, None)->String.split("|")
  target->Array.setUnsafe(6, "E0000000")
  target->Array.setUnsafe(7, "")
  equal(run.log(2400.0, target->Array.join("|")).alerts, [])
  target->Array.setUnsafe(6, player.id)
  target->Array.setUnsafe(7, player.name)
  partial(
    run.log(2500.0, target->Array.join("|")).alerts,
    [{"messageKey": "thunderSwapAway", "severity": "alert"}],
  )
  target->Array.setUnsafe(6, otherElementPlayer.id)
  target->Array.setUnsafe(7, otherElementPlayer.name)
  equal(run.log(5500.0, target->Array.join("|")).alerts, [])
})

let blasterPacket = heading =>
  `264 108:40000020:BAE3:00000664:0::::${Driver.text(heading)}:E0000000`
[
  ("clockwise", -3.0 *. Math.Constants.pi /. 4.0, "ENE", "2번째: 동북동"),
  ("counterclockwise", 3.0 *. Math.Constants.pi /. 4.0, "WNW", "2번째: 서북서"),
]->Array.forEach(((id, heading, dir, ko)) =>
  checkAsync(
    "dancing-mad",
    `derives the ${Driver.text(id)} player route from the first two blaster packets`,
    async () => {
      let run = enter()
      run.log(86000.0, Input.cast("BB00", chaos, None, None))->ignore
      equal(run.log(86900.0, blasterPacket(Math.Constants.pi)).alerts, [])
      equal(run.log(87000.0, blasterPacket(Math.Constants.pi)).alerts, [])
      partial(
        run.log(88900.0, blasterPacket(heading)).alerts,
        [
          {
            "messageKey": `ultimaBlaster.${Driver.text(id)}`,
            "durationMs": 10000.0,
            "dueMs": 88900.0,
            "values": {"first": "N"},
          },
        ],
      )
      let route = EncounterScenario.at(run.log(96900.0, mark("0151", ())).alerts, 0)
      partial(
        route,
        {
          "messageKey": "ultimaBlasterNumberDirection",
          "durationMs": 12000.0,
          "values": {"number": 2.0, "dir": dir},
        },
      )
      let catalog = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
      equal(
        translatedMessage(
          catalog,
          "ultimaBlasterNumberDirection",
          Some({values: ?renderValues(route)}),
        ),
        Some(ko),
      )
    },
  )
)

check(
  "dancing-mad",
  "keeps the opening route when both blaster pulses arrive outside their nominal windows",
  () => {
    let run = enter()
    run.log(86000.0, Input.cast("BB00", chaos, None, None))->ignore
    run.log(88100.0, blasterPacket(Math.Constants.pi))->ignore
    partial(
      run.log(90100.0, blasterPacket(-3.0 *. Math.Constants.pi /. 4.0)).alerts,
      [{"messageKey": "ultimaBlaster.clockwise", "values": {"first": "N"}}],
    )
    partial(
      run.log(96900.0, mark("0151", ())).alerts,
      [{"messageKey": "ultimaBlasterNumberDirection", "values": {"number": 2.0, "dir": "ENE"}}],
    )
  },
)

check(
  "dancing-mad",
  "uses only the personal number when only one blaster pulse was observed",
  () => {
    let run = enter()
    run.log(86000.0, Input.cast("BB00", chaos, None, None))->ignore
    run.log(88900.0, blasterPacket(-3.0 *. Math.Constants.pi /. 4.0))->ignore
    partial(
      run.log(96900.0, mark("01B8", ())).alerts,
      [{"messageKey": "ultimaBlasterNumber", "values": {"number": 8.0}}],
    )
  },
)

check("dancing-mad", "keeps the blaster direction unresolved after a skipped heading", () => {
  let run = enter()
  run.log(86000.0, Input.cast("BB00", chaos, None, None))->ignore
  run.log(86900.0, blasterPacket(Math.Constants.pi))->ignore
  run.log(90900.0, blasterPacket(-.Math.Constants.pi /. 2.0))->ignore
  partial(
    run.log(96900.0, mark("01B8", ())).alerts,
    [{"messageKey": "ultimaBlasterNumber", "values": {"number": 8.0}}],
  )
})

check(
  "dancing-mad",
  "recovers the personal number after a mid-fight join on a blaster packet",
  () => {
    let run = enter()
    run.log(500.0, blasterPacket(Math.Constants.pi))->ignore
    partial(
      run.log(510.0, mark("0152", ())).alerts,
      [{"messageKey": "ultimaBlasterNumber", "values": {"number": 3.0}}],
    )
  },
)

check("dancing-mad", "keeps the jump bait preview ten seconds after Implosion resolves", () => {
  let run = enter()
  run.log(1000.0, director("14"))->ignore
  run.log(2000.0, Input.action("BAFD", chaos, None))->ignore
  equal(run.tick(11999.0).alerts, [])
  partial(
    run.tick(12000.0).alerts,
    [{"messageKey": "umbraBaitJump", "severity": "info", "dueMs": 12000.0}],
  )
})

let removeAccretion = (target: Input.actor) =>
  `StatusRemove 1E:644:Accretion:0.00:${Driver.text(chaos.id)}:${Driver.text(
      chaos.name,
    )}:${Driver.text(target.id)}:${Driver.text(target.name)}:00:50000:50000`
let openAccretion = (strategy, ~job=24.0, ()) => {
  let run = enter(~options=dict{"dt-ultimate-dancing-mad.accretion": strategy}, ~job, ())
  run.log(1000.0, director("14"))->ignore
  run.log(
    1010.0,
    "AddCombatant 03:10000002:Partner:17:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0",
  )->ignore
  run.log(2000.0, Input.gain("BBD", kefka, player, None, None))->ignore
  run.log(2020.0, Input.gain("644", chaos, otherElementPlayer, Some("00"), Some(14.0)))->ignore
  run.log(2050.0, Input.gain("644", chaos, player, Some("00"), Some(14.0)))->ignore
  run.log(2090.0, Input.gain("BBC", kefka, otherElementPlayer, None, None))->ignore
  run
}
[
  ("role", "Player", "Partner", "first", "2: 혼돈의 진흙 나 => Partner"),
  ("line", "Partner", "Player", "second", "2: 혼돈의 진흙 Partner => 나"),
]->Array.forEach(((strategy, first, second, self, text)) =>
  checkAsync(
    "dancing-mad",
    `collects the ${Driver.text(strategy)} healing order at the original 200 ms deadline`,
    async () => {
      let run = openAccretion(strategy, ())
      equal(run.tick(2199.0).alerts, [])
      let alert = EncounterScenario.at(run.tick(2200.0).alerts, 0)
      partial(
        alert,
        {
          "messageKey": "accretionHealingOrder",
          "durationMs": 5000.0,
          "dueMs": 2200.0,
          "values": {"number": 2.0, "first": first, "second": second, "self": self},
        },
      )
      let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
      equal(
        translatedMessage(ko, "accretionHealingOrder", Some({values: ?renderValues(alert)})),
        Some(text),
      )
      let en = await ContentRuntime.createI18n("en", dancingMad.catalogs)
      equal(
        translatedMessage(en, "accretionHealingOrder", Some({values: ?renderValues(alert)})),
        Some(self == "first" ? "2: Accretion on YOU => Partner" : "2: Accretion on Partner => YOU"),
      )
    },
  )
)

check(
  "dancing-mad",
  "waits for Earth Resistance Down to expire and heals the remaining observed target",
  () => {
    let run = openAccretion("role", ())
    run.tick(2200.0)->ignore
    run.log(4600.0, Input.gain("D2C", chaos, otherElementPlayer, Some("00"), Some(1.96)))->ignore
    run.log(4650.0, removeAccretion(player))->ignore
    run.log(4660.0, removeAccretion({id: "10000003", name: "Unrelated"}))->ignore
    equal(run.tick(6559.0).alerts, [])
    partial(
      run.tick(6560.0).alerts,
      [
        {
          "messageKey": "accretionHealTarget",
          "severity": "alert",
          "dueMs": 6560.0,
          "values": {"player": "Partner"},
        },
      ],
    )
  },
)

check("dancing-mad", "drops the pending Accretion heal when both targets are already clear", () => {
  let run = openAccretion("line", ())
  run.tick(2200.0)->ignore
  run.log(4600.0, Input.gain("D2C", chaos, player, Some("00"), Some(1.96)))->ignore
  run.log(4650.0, removeAccretion(player))->ignore
  run.log(4660.0, removeAccretion(otherElementPlayer))->ignore
  equal(run.tick(6560.0).alerts, [])
})

let holeActors = ["4000000A", "4000000B", "4000000C"]
let spawnTether = actor => `272 110:${actor}:${Driver.text(player.id)}:0054:01`
let holeTether = actor =>
  `Tether 23:${actor}:Black Hole:${Driver.text(player.id)}:${Driver.text(
      player.name,
    )}:0000:0000:0054:00000000:0000:0000`
let pulse = () =>
  Input.action("BAFC", {id: EncounterScenario.at(holeActors, 0), name: "Black Hole"}, None)
let openBlackHoles = (~strategy="none", ~direction="true", ~job=19.0, ()) => {
  let run = enter(
    ~options=dict{
      "dt-ultimate-dancing-mad.blackHole": strategy,
      "dt-ultimate-dancing-mad.blackHoleTether": direction,
    },
    ~job,
    (),
  )
  run.log(1000.0, Input.action("BAE5", kefka, None))->ignore
  run.log(1100.0, "261 105:Add:4000000A:BNpcID:4C38:PosX:100:PosY:83")->ignore
  run.log(1110.0, "261 105:Add:4000000B:BNpcID:4C38:PosX:117:PosY:100")->ignore
  run.log(
    1120.0,
    "AddCombatant 03:4000000C:Black Hole:00:64:0000:00::0:19512:1:1:0:0:0:0:100:117:0:0",
  )->ignore
  run
}
let spawnLayout = (run: Driver.driver, at, count) => {
  holeActors
  ->Array.slice(~start=0, ~end=Int.fromFloat(count))
  ->Array.forEachWithIndex((actor, ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(at +. index, spawnTether(actor))->ignore
  })
  run.tick(at +. 100.0).alerts
}
[60960.0, 63001.0]->Array.forEach(thirdPulse =>
  check(
    "dancing-mad",
    `follows all ten Nothingness rounds when the third pulse is at ${Driver.text(thirdPulse)} ms`,
    () => {
      let run = openBlackHoles()
      let observed = [
        (Some(23000.0), 1.0, 30440.0),
        (Some(35300.0), 2.0, 37490.0),
        (Some(54800.0), 3.0, thirdPulse),
        (None, 0.0, 66000.0),
        (None, 0.0, 71100.0),
        (Some(88500.0), 3.0, 95200.0),
        (None, 0.0, 100300.0),
        (None, 0.0, 105480.0),
        (Some(123500.0), 2.0, 129000.0),
        (Some(132500.0), 1.0, 136000.0),
      ]
      observed->Array.forEach(
        ((spawn, count, impact)) => {
          spawn->Option.forEach(at => spawnLayout(run, at, count)->ignore)
          let row = pulse()
          run.log(impact, row)->ignore
          run.log(impact +. 1100.0, row)->ignore
        },
      )
      equal(
        run.alerts->Array.map(
          alert => (
            alert.SessionFrame.messageKey,
            renderValues(alert)->Option.flatMap(values => values->Dict.get("round")),
          ),
        ),
        [
          ("blackHoleOne", Some(ContentRuntime.Number(1.0))),
          ("blackHoleTwo", Some(ContentRuntime.Number(2.0))),
          ("blackHoleThree", Some(ContentRuntime.Number(3.0))),
          ("blackHolePulse", Some(ContentRuntime.Number(4.0))),
          ("blackHolePulse", Some(ContentRuntime.Number(5.0))),
          ("blackHoleThree", Some(ContentRuntime.Number(6.0))),
          ("blackHolePulse", Some(ContentRuntime.Number(7.0))),
          ("blackHolePulse", Some(ContentRuntime.Number(8.0))),
          ("blackHoleTwo", Some(ContentRuntime.Number(9.0))),
          ("blackHoleOne", Some(ContentRuntime.Number(10.0))),
          ("blackHoleBaitPuddles", None),
        ],
      )
    },
  )
)

check(
  "dancing-mad",
  "combines duplicate spawn and network observations and recovers after a lost Nothingness hit",
  () => {
    let run = openBlackHoles()
    run.log(23200.0, Input.action("BAFB", exdeath, None))->ignore
    run.log(30440.0, pulse())->ignore
    run.log(35300.0, spawnTether(EncounterScenario.at(holeActors, 0)))->ignore
    equal(run.log(35310.0, holeTether(EncounterScenario.at(holeActors, 0))).alerts, [])
    partial(
      run.log(35330.0, holeTether(EncounterScenario.at(holeActors, 1))).alerts,
      [
        {
          "messageKey": "blackHoleTwo",
          "dueMs": 35330.0,
          "values": {"round": 2.0, "dir1": "N", "dir2": "E"},
        },
      ],
    )
    equal(run.tick(35400.0).alerts, [])
    run.log(53300.0, Input.action("BAE9", kefka, None))->ignore
    partial(
      spawnLayout(run, 54800.0, 3.0),
      [
        {
          "messageKey": "blackHoleThree",
          "dueMs": 54900.0,
          "values": {"round": 3.0, "dir1": "N", "dir2": "E", "dir3": "S"},
        },
      ],
    )
    partial(
      run.log(60960.0, pulse()).alerts,
      [{"messageKey": "blackHolePulse", "values": {"round": 4.0}}],
    )
  },
)

check(
  "dancing-mad",
  "keeps a late opening tether in round one until Nothingness is observed",
  () => {
    let run = openBlackHoles()
    partial(
      spawnLayout(run, 32000.0, 1.0),
      [{"messageKey": "blackHoleOne", "values": {"round": 1.0}}],
    )
    run.log(32500.0, pulse())->ignore
    partial(
      spawnLayout(run, 35300.0, 2.0),
      [{"messageKey": "blackHoleTwo", "values": {"round": 2.0}}],
    )
  },
)

check("dancing-mad", "recovers the first tether layout from Black Hole when Max is missing", () => {
  let run = enter()
  run.log(23000.0, Input.action("BAFB", exdeath, None))->ignore
  run.log(23100.0, spawnTether(EncounterScenario.at(holeActors, 0)))->ignore
  run.log(23150.0, "261 105:Add:4000000A:BNpcID:4C38:PosX:100:PosY:83")->ignore
  partial(
    run.tick(23200.0).alerts,
    [{"messageKey": "blackHoleOne", "values": {"round": 1.0, "dir1": "N"}}],
  )
})

[("dsa", 1.0, 23.0), ("sda", 2.0, 24.0)]->Array.forEach(((strategy, swapIndex, job)) =>
  check("dancing-mad", `keeps the ${Driver.text(strategy)} handoff in its role slot`, () => {
    let run = openBlackHoles(~strategy, ~direction="clock", ~job, ())
    run.log(2000.0, Input.gain("BBD", kefka, player, None, None))->ignore
    run.log(2030.0, Input.gain("644", chaos, otherElementPlayer, None, None))->ignore
    run.log(2050.0, Input.gain("644", chaos, {id: "10000003", name: "Other"}, None, None))->ignore
    run.log(30440.0, pulse())->ignore
    run.log(37490.0, pulse())->ignore
    partial(
      spawnLayout(run, 54800.0, 3.0),
      [
        {
          "messageKey": "blackHole.prepareClock",
          "severity": "info",
          "values": {"round": 3.0, "slot": swapIndex},
        },
      ],
    )
    partial(
      run.log(60960.0, pulse()).alerts,
      [
        {
          "messageKey": "blackHole.takeClock",
          "severity": "alert",
          "values": {"round": 4.0, "slot": swapIndex},
        },
      ],
    )
    partial(
      run.log(66000.0, pulse()).alerts,
      [{"messageKey": "blackHole.keep", "severity": "info", "values": {"round": 5.0}}],
    )
  })
)

checkAsync(
  "dancing-mad",
  "orders the modified double tether clockwise from the observed Kefka side",
  async () => {
    let run = openBlackHoles(~strategy="modified", ~direction="true", ())
    run.log(2000.0, Input.gain("BBE", kefka, player, None, None))->ignore
    [
      30440.0,
      37490.0,
      60960.0,
      66000.0,
      71100.0,
      95200.0,
      100300.0,
      105480.0,
    ]->Array.forEach(at => {
      run.log(at, pulse())->ignore
    })
    run.log(
      116950.0,
      `271 10F:${Driver.text(kefka.id)}:${Driver.text(Math.Constants.pi /. 2.0)}:00:00:100:100:0`,
    )->ignore
    run.log(117000.0, `273 111:${Driver.text(kefka.id)}:0197:1E44:0:0:0`)->ignore
    partial(
      run.tick(117100.0).alerts,
      [{"messageKey": "whiteHoleHealKefka", "durationMs": 9100.0, "values": {"dir": "W"}}],
    )
    let assignment = EncounterScenario.at(spawnLayout(run, 123500.0, 2.0), 0)
    partial(
      assignment,
      {
        "messageKey": "blackHole.takeBothDirections",
        "severity": "alert",
        "values": {"round": 9.0, "dir1": "N", "dir2": "E"},
      },
    )
    let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
    equal(
      translatedMessage(
        ko,
        "blackHole.takeBothDirections",
        Some({values: ?renderValues(assignment)}),
      ),
      Some("9: 북/동 선 가져오기"),
    )
  },
)

check(
  "dancing-mad",
  "keeps the White Hole heal timing without using a replacement Kefka's heading",
  () => {
    let run = openBlackHoles()
    run.log(80000.0, Input.action("C4BA", kefka, None))->ignore
    [95200.0, 100300.0, 105480.0]->Array.forEach(at => {
      run.log(at, pulse())->ignore
    })
    run.log(117000.0, `273 111:${Driver.text(kefka.id)}:0197:1E44:0:0:0`)->ignore
    run.log(117010.0, `261 105:Remove:${Driver.text(kefka.id)}`)->ignore
    run.log(117020.0, `261 105:Add:${Driver.text(kefka.id)}`)->ignore
    run.log(117030.0, Input.cast("BAE5", kefka, None, None))->ignore
    run.log(
      117040.0,
      `271 10F:${Driver.text(kefka.id)}:${Driver.text(Math.Constants.pi /. 2.0)}:00:00:100:100:0`,
    )->ignore
    equal(run.tick(117099.0).alerts, [])
    partial(
      run.tick(117100.0).alerts,
      [{"messageKey": "whiteHoleHeal", "dueMs": 117100.0, "durationMs": 9100.0}],
    )
  },
)

check(
  "dancing-mad",
  "recovers the final tether pair at the White Hole cast with no preceding pulses",
  () => {
    let run = openBlackHoles()
    partial(
      run.log(116000.0, Input.cast("BD66", exdeath, None, None)).alerts,
      [{"messageKey": "whiteHoleHeal"}],
    )
    partial(
      spawnLayout(run, 123500.0, 2.0),
      [{"messageKey": "blackHoleTwo", "values": {"round": 9.0}}],
    )
  },
)

[
  ("dsa", 23.0, "blackHole.takeClock"),
  ("sda", 19.0, "blackHole.takeClock"),
  ("modified", 23.0, "blackHole.prepareBoth"),
]->Array.forEach(((strategy, job, key)) =>
  check(
    "dancing-mad",
    `assigns the opening single tether or next pair for ${Driver.text(strategy)}`,
    () => {
      let run = openBlackHoles(~strategy, ~direction="clock", ~job, ())
      run.log(2000.0, Input.gain("BBC", kefka, player, None, None))->ignore
      run.log(2030.0, Input.gain("644", chaos, otherElementPlayer, None, None))->ignore
      run.log(2050.0, Input.gain("644", chaos, {id: "10000003", name: "Other"}, None, None))->ignore
      partial(spawnLayout(run, 23000.0, 1.0), [{"messageKey": key, "values": {"round": 1.0}}])
    },
  )
)

check(
  "dancing-mad",
  "retains the second Accretion player's assignment after the healing debuff clears",
  () => {
    let run = openBlackHoles(~strategy="dsa", ~direction="clock", ~job=24.0, ())
    run.log(2000.0, Input.gain("BBD", kefka, player, None, None))->ignore
    run.log(2050.0, Input.gain("644", chaos, player, None, None))->ignore
    run.log(2100.0, removeAccretion(player))->ignore
    run.log(80000.0, Input.action("C4BA", kefka, None))->ignore
    partial(
      spawnLayout(run, 88500.0, 3.0),
      [{"messageKey": "blackHole.takeClock", "values": {"round": 6.0, "slot": 3.0}}],
    )
    partial(
      run.log(95200.0, pulse()).alerts,
      [{"messageKey": "blackHole.keep", "values": {"round": 7.0}}],
    )
    partial(
      run.log(100300.0, pulse()).alerts,
      [{"messageKey": "blackHole.keep", "values": {"round": 8.0}}],
    )
  },
)

[
  (19.0, "stack", "knockDownStackThenTowers", "knockDownStackMiddle"),
  (23.0, "towers", "knockDownTowersThenStack", "global.getTowers"),
]->Array.forEach(((job, preview, exchange, second)) =>
  check(
    "dancing-mad",
    `keeps the Knock Down and Blizzard warnings in order for job ${Driver.text(job)}`,
    () => {
      let run = enter(~options=dict{}, ~job, ())
      run.log(1000.0, director("14"))->ignore
      run.log(
        1010.0,
        "AddCombatant 03:10000002:Partner:18:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0",
      )->ignore
      run.log(3000.0, Input.cast("BB0D", exdeath, None, None))->ignore
      partial(
        run.log(5000.0, mark("00A1", ~target=otherElementPlayer, ())).alerts,
        [{"messageKey": "knockDownPuddle", "durationMs": 2600.0, "values": {"followup": preview}}],
      )
      partial(
        run.log(6000.0, Input.cast("BB0D", kefka, None, None)).alerts,
        [{"messageKey": exchange, "durationMs": 2800.0}],
      )
      run.log(8500.0, Input.action("BB02", chaos, None))->ignore
      partial(
        run.log(9500.0, mark("00A1", ~target=otherElementPlayer, ())).alerts,
        [{"messageKey": second}],
      )
      partial(
        run.log(11000.0, Input.cast("BB11", exdeath, None, None)).alerts,
        job == 19.0 ? [] : [{"messageKey": "knockDownKeepMoving", "durationMs": 1500.0}],
      )
      partial(
        run.log(12000.0, Input.action("BB03", chaos, None)).alerts,
        job == 19.0 ? [{"messageKey": "knockDownKeepMoving", "durationMs": 3200.0}] : [],
      )
    },
  )
)

let openGrandCross = () => {
  let run = enter()
  run.log(1000.0, Input.action("C2DC", kefka, None))->ignore
  run
}
checkAsync(
  "dancing-mad",
  "retains the assigned first and third tells across duplicate packets and original warning delays",
  async () => {
    let run = openGrandCross()
    run.log(5900.0, truthTell(neoExdeath, "462"))->ignore
    run.log(
      6008.0,
      Input.cast("BB14", neoExdeath, None, None)->String.replace(":1.50:", ":8.70:"),
    )->ignore
    equal(run.tick(9707.0).alerts, [])
    partial(run.tick(9708.0).alerts, [{"messageKey": "global.aoe", "dueMs": 9708.0}])
    run.log(11000.0, truthTell(chaos, "0460"))->ignore
    run.log(11103.0, Input.cast("BB20", kefka, None, None))->ignore
    run.log(11200.0, truthTell(chaos, "460"))->ignore
    partial(
      run.tick(12103.0).alerts,
      [
        {
          "messageKey": "crossChaosOrder",
          "values": {"element": "puddles", "timing": "short"},
          "dueMs": 12103.0,
        },
      ],
    )
    run.log(14994.0, Input.gain("15A8", neoExdeath, player, Some("00"), Some(51.0)))->ignore
    equal(run.tick(15093.0).alerts, [])
    let first = EncounterScenario.at(run.tick(15094.0).alerts, 0)
    partial(
      first,
      {"messageKey": "crossEarlyPersonal", "values": {"action": "spread", "timing": "short"}},
    )
    let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
    equal(
      translatedMessage(ko, "crossEarlyPersonal", Some({values: ?renderValues(first)})),
      Some("전체 공격 + 첫 번째 산개"),
    )
    run.log(20840.0, truthTell(neoExdeath, "461"))->ignore
    run.log(29907.0, Input.gain("15A9", neoExdeath, player, Some("00"), Some(61.0)))->ignore
    partial(
      run.tick(30007.0).alerts,
      [{"messageKey": "crossEarlyPersonal", "values": {"action": "spread", "timing": "long"}}],
    )
  },
)

check(
  "dancing-mad",
  "recovers a later tell from its corresponding duration when the phase opener is absent",
  () => {
    let run = enter()
    run.log(1000.0, truthTell(neoExdeath, "461"))->ignore
    run.log(10000.0, Input.gain("15A8", neoExdeath, player, Some("00"), Some(36.0)))->ignore
    partial(
      run.tick(10100.0).alerts,
      [{"messageKey": "crossEarlyPersonal", "values": {"action": "stack", "timing": "short"}}],
    )
  },
)

[
  ("C392", "566", "right", "blue"),
  ("C393", "1C6", "left", "blue"),
  ("C3A1", "1C6", "left", "purple"),
  ("C3A2", "566", "left", "blue"),
]->Array.forEach(((ability, status, side, color)) =>
  check(
    "dancing-mad",
    `chooses the Flood color from ${Driver.text(ability)} with status ${Driver.text(status)}`,
    () => {
      let run = openGrandCross()
      let wound = status == "566" && ability == "C392" ? "1318" : "1317"
      run.log(46261.0, Input.gain(wound, neoExdeath, player, None, None))->ignore
      run.log(46280.0, Input.gain(status, neoExdeath, player, None, None))->ignore
      partial(run.tick(46361.0).alerts, [{"messageKey": "crossWound", "dueMs": 46361.0}])
      partial(
        run.log(51982.0, Input.cast(ability, neoExdeath, None, None)).alerts,
        [{"messageKey": "crossFlood", "values": {"color": color, "side": side}}],
      )
    },
  )
)

check(
  "dancing-mad",
  "carries a known personal stack and bomb from the Flood preview into the safe-move cue",
  () => {
    let run = openGrandCross()
    run.log(5900.0, truthTell(neoExdeath, "461"))->ignore
    run.log(14990.0, Input.gain("15A8", neoExdeath, player, Some("00"), Some(51.0)))->ignore
    run.log(15000.0, Input.gain("15AA", neoExdeath, player, Some("00"), Some(51.0)))->ignore
    run.log(46261.0, Input.gain("1317", neoExdeath, player, None, None))->ignore
    run.log(46262.0, Input.gain("1558", neoExdeath, player, None, None))->ignore
    run.tick(46362.0)->ignore
    partial(
      run.log(51982.0, Input.cast("C3A2", neoExdeath, None, None)).alerts,
      [
        {
          "messageKey": "crossFloodBomb",
          "values": {"color": "blue", "side": "left", "action": "stack", "bomb": "move"},
        },
      ],
    )
    partial(
      run.log(57474.0, Input.action("C394", neoExdeath, None)).alerts,
      [{"messageKey": "crossPersonalBomb", "values": {"action": "stack", "bomb": "move"}}],
    )
    equal(run.log(57480.0, Input.action("C395", neoExdeath, None)).alerts, [])
    equal(run.tick(62999.0).alerts, [])
    partial(
      run.tick(63000.0).alerts,
      [{"messageKey": "crossKeepMoving", "durationMs": 3000.0, "dueMs": 63000.0}],
    )
  },
)

checkAsync(
  "dancing-mad",
  "retains both Shriek deadlines and lists only the observed targets",
  async () => {
    let run = openGrandCross()
    run.log(5900.0, truthTell(neoExdeath, "462"))->ignore
    run.log(15000.0, Input.gain("15A7", neoExdeath, player, Some("00"), Some(60.0)))->ignore
    run.log(
      15005.0,
      Input.gain("15A7", neoExdeath, otherElementPlayer, Some("00"), Some(60.0)),
    )->ignore
    run.tick(15100.0)->ignore
    equal(run.tick(66099.0).alerts, [])
    partial(
      run.tick(66100.0).alerts,
      [{"messageKey": "crossShriekLater", "severity": "info", "dueMs": 66100.0}],
    )
    equal(run.tick(71999.0).alerts, [])
    let alert = EncounterScenario.at(run.tick(72000.0).alerts, 0)
    partial(
      alert,
      {
        "messageKey": "crossShriek",
        "durationMs": 3000.0,
        "dueMs": 72000.0,
        "values": {"gaze": "away", "targets": "withYou", "players": "Partner"},
      },
    )
    let en = await ContentRuntime.createI18n("en", dancingMad.catalogs)
    equal(
      translatedMessage(en, "crossShriek", Some({values: ?renderValues(alert)})),
      Some("Look Away From YOU and Partner"),
    )
  },
)

[
  ("460", "global.bigAoe", 81850.0, 9100.0),
  ("45F", "crossUpsurgePlan", 86550.0, 4400.0),
]->Array.forEach(((truth, upsurge, time, duration)) =>
  check(
    "dancing-mad",
    `retains the long-debuff expiry and duration for Entropy tell ${Driver.text(truth)}`,
    () => {
      let run = openGrandCross()
      run.log(5900.0, truthTell(neoExdeath, "462"))->ignore
      run.log(11000.0, truthTell(chaos, truth))->ignore
      run.log(14994.0, Input.gain("15A8", neoExdeath, player, Some("00"), Some(76.0)))->ignore
      run.log(21850.0, Input.gain("15AB", chaos, player, Some("00"), Some(60.0)))->ignore
      partial(
        run.log(79167.0, Input.cast("C24A", kefka, None, None)).alerts,
        [{"messageKey": upsurge}],
      )
      equal(run.tick(time -. 1.0).alerts, [])
      partial(
        run.tick(time).alerts,
        [
          {
            "messageKey": "crossPersonalAction",
            "severity": "alert",
            "dueMs": time,
            "durationMs": duration,
            "values": {"action": "spread"},
          },
        ],
      )
    },
  )
)

check(
  "dancing-mad",
  "uses the corresponding Chaos signal for the Shriek-expiry preparation and fake spray reminder",
  () => {
    let run = openGrandCross()
    run.log(11000.0, truthTell(chaos, "45F"))->ignore
    run.log(
      15000.0,
      Input.gain("15A7", neoExdeath, otherElementPlayer, Some("00"), Some(60.0)),
    )->ignore
    run.log(21850.0, Input.gain("15AB", chaos, player, Some("00"), Some(60.0)))->ignore
    run.log(25900.0, truthTell(chaos, "45F"))->ignore
    run.log(
      29900.0,
      Input.gain("15A7", neoExdeath, otherElementPlayer, Some("00"), Some(69.0)),
    )->ignore
    run.log(35580.0, Input.gain("15AC", chaos, player, Some("00"), Some(69.0)))->ignore
    partial(
      run.tick(75000.0).alerts,
      [{"messageKey": "crossStackDonuts", "durationMs": 6900.0, "dueMs": 75000.0}],
    )
    partial(
      run.tick(98900.0).alerts,
      [{"messageKey": "global.baitPuddles", "durationMs": 6900.0, "dueMs": 98900.0}],
    )
    equal(run.tick(104579.0).alerts, [])
    partial(run.tick(104580.0).alerts, [{"messageKey": "crossMoveAway", "dueMs": 104580.0}])
  },
)

let chargedGrandCross = () => {
  let run = enter()
  run.log(62000.0, Input.cast("BAA4", kefka, None, None))->ignore
  run.log(67500.0, Input.gain("5CD", kefka, kefka, None, None))->ignore
  run.log(67520.0, mark("02A6", ()))->ignore
  run.log(67540.0, Input.cast("C5DE", kefka, None, None))->ignore
  run.tick(67600.0)->ignore
  run.log(85900.0, mark("02A3", ()))->ignore
  run.log(85920.0, Input.gain("5CC", kefka, kefka, None, None))->ignore
  run.log(85940.0, Input.cast("BA95", kefka, None, None))->ignore
  run.tick(86020.0)->ignore
  run.log(90000.0, mark("02A4", ()))->ignore
  run.log(
    92000.0,
    `StatusRemove 1E:5CA:Mana Charged:0.00:${Driver.text(kefka.id)}:${Driver.text(
        kefka.name,
      )}:${Driver.text(kefka.id)}:${Driver.text(kefka.name)}:00:50000:50000`,
  )->ignore
  run
}
let releaseCast = Input.cast("BAA5", kefka, None, None)->String.replace(":1.50:", ":6.70:")
check(
  "dancing-mad",
  "compares fresh Release tells with the separately stored Ice and Thunder hints",
  () => {
    let run = chargedGrandCross()
    run.log(97000.0, mark("02A5", ()))->ignore
    run.log(97010.0, mark("02A3", ()))->ignore
    run.log(98000.0, releaseCast)->ignore
    equal(run.tick(104999.0).alerts, [])
    partial(
      run.tick(105000.0).alerts,
      [{"messageKey": "magicLineOnly", "severity": "info", "dueMs": 105000.0}],
    )
  },
)

check(
  "dancing-mad",
  "leaves old charge tells out of Mana Release and keeps a newly confirmed single element",
  () => {
    let run = chargedGrandCross()
    run.log(98000.0, releaseCast)->ignore
    equal(run.tick(105000.0).alerts, [])
    run.log(107000.0, mark("02A6", ()))->ignore
    run.log(108000.0, releaseCast)->ignore
    partial(
      run.tick(115000.0).alerts,
      [{"messageKey": "crossAvoidThunder", "severity": "info", "dueMs": 115000.0}],
    )
  },
)

checkAsync(
  "dancing-mad",
  "combines the confirmed Mana Release route with real Dynamic Fluid",
  async () => {
    let run = openGrandCross()
    run.log(25900.0, truthTell(chaos, "460"))->ignore
    run.log(35580.0, Input.gain("15AC", chaos, player, Some("00"), Some(69.0)))->ignore
    run.log(62000.0, Input.cast("BAA4", kefka, None, None))->ignore
    run.log(67520.0, mark("02A6", ()))->ignore
    run.log(67530.0, Input.gain("5CD", kefka, kefka, None, None))->ignore
    run.log(85900.0, mark("02A3", ()))->ignore
    run.log(85920.0, Input.gain("5CC", kefka, kefka, None, None))->ignore
    run.log(97000.0, mark("02A6", ()))->ignore
    run.log(97010.0, mark("02A4", ()))->ignore
    run.log(98000.0, releaseCast)->ignore
    let alert = EncounterScenario.at(run.tick(105000.0).alerts, 0)
    partial(
      alert,
      {"messageKey": "crossReleaseDonut", "values": {"tell": "magicConeOnly"}, "dueMs": 105000.0},
    )
    let ko = await ContentRuntime.createI18n("ko", dancingMad.catalogs)
    equal(
      translatedMessage(ko, "crossReleaseDonut", Some({values: ?renderValues(alert)})),
      Some("부채꼴만 + 도넛 안으로"),
    )
  },
)

check("dancing-mad", "routes Ultima Upsurge around the two phase-four centre moves", () => {
  let run = openGrandCross()
  run.log(4100.0, Input.action("C3FD", kefka, None))->ignore
  partial(
    run.log(79000.0, Input.cast("C24A", kefka, None, None)).alerts,
    [{"messageKey": "global.bigAoe", "durationMs": 5000.0}],
  )
  run.log(116300.0, Input.action("C3FD", kefka, None))->ignore
  partial(
    run.log(118000.0, Input.cast("C24A", kefka, None, None)).alerts,
    [{"messageKey": "global.bigAoe", "durationMs": 3000.0}],
  )
})

[director("22"), Input.cast("BB40", kefka, None, None)]->Array.forEach(line =>
  check("dancing-mad", `recovers the final Ultima Upsurge warning from ${line}`, () => {
    let run = enter()
    run.log(1000.0, line)->ignore
    partial(
      run.log(2000.0, Input.cast("C24A", kefka, None, None)).alerts,
      [{"messageKey": "global.bigAoe", "durationMs": 3000.0}],
    )
  })
)

check(
  "dancing-mad",
  "deduplicates timer drift within a Grand Cross bomb wave and preserves the longer wave",
  () => {
    let run = openGrandCross()
    run.log(5900.0, truthTell(neoExdeath, "461"))->ignore
    run.log(15000.0, Input.gain("15AA", neoExdeath, player, Some("00"), Some(51.0)))->ignore
    run.log(15100.0, Input.gain("15AA", neoExdeath, player, Some("00"), Some(50.9)))->ignore
    run.log(15200.0, Input.gain("15AA", neoExdeath, player, Some("00"), Some(76.0)))->ignore
    run.tick(62999.0)->ignore
    partial(run.tick(63000.0).alerts, [{"messageKey": "crossKeepMoving", "dueMs": 63000.0}])
    partial(run.tick(88200.0).alerts, [{"messageKey": "crossKeepMoving", "dueMs": 88200.0}])
  },
)

check("dancing-mad", "a late cannon row cannot schedule a second tower decision", () => {
  let run = enter()
  let (first, late) = Input.twoTargetRows("BAA8", image, "AF23")
  run.log(200.0, first)->ignore
  partial(run.tick(300.0).alerts, [{"messageKey": "waveCannonCheckTowers"}])
  run.log(1300.0, late)->ignore
  equal(run.tick(1400.0).alerts, [])
})

["BABC", "BABD"]->Array.forEach(id =>
  check("dancing-mad", "Kefka raidwide priority for " ++ id, () => {
    let run = enter()
    partial(
      run.log(1000.0, Input.cast(id, kefka, None, None)).alerts,
      [{"messageKey": "global.bigAoe", "dueMs": 1000.0, "severity": "alert"}],
    )
  })
)
