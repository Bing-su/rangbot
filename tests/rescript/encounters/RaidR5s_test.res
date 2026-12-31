open EncounterTimelineScenario
let entry = registration("dt-raid-r5s")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "Dancing Green"}
let frog: Input.actor = {id: "40000002", name: "Frogtourage"}
let player: Input.actor = {id: "10FF0001", name: "Player"}
let other: Input.actor = {id: "10FF0002", name: "Other"}
let driver = () => {
  let run = createDriver(registration, "r5s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E9"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 24.0,
    }),
  )->ignore
  run
}
let cast = id => Input.cast(id, boss, None, None)
let deepCutMarker = id => `TargetIcon 1B:${id}:Player:0000:0000:01D7:0000:0000:0000`
check("r5s", "uses actor identity for paired Deep Cuts and clears a half-pair on wipe", () => {
  let run = driver()
  equal(run.log(100.0, deepCutMarker(other.id)).alerts, [])
  partial(
    run.log(200.0, deepCutMarker(player.id)).alerts,
    [{"messageKey": "global.tankCleaveOnYou", "severity": "info", "dueMs": 200.0}],
  )
  run.log(300.0, deepCutMarker(player.id))->ignore
  run.log(400.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(run.log(500.0, deepCutMarker(other.id)).alerts, [])
  partial(
    run.log(600.0, deepCutMarker("10FF0003")).alerts,
    [{"messageKey": "global.avoidTankCleave", "severity": "info", "dueMs": 600.0}],
  )
})

[("en", "Dancing Green", "Unknown"), ("ko", "댄싱 그린", "알 수 없음")]->Array.forEach(((
  language,
  name,
  text,
)) =>
  checkAsync(
    "r5s",
    `recovers Encore forecasts without inventing missing dance directions in ${Driver.text(
        language,
      )}`,
    async () => {
      let run = driver()
      let source: Input.actor = {...boss, name}
      run.log(1000.0, Input.action("A370", source, None))->ignore
      equal(remaining(run, "/get-down-out-protean-1-3826"), Some(300.0))
      partial(
        run.log(2000.0, Input.cast("A390", source, None, None)).alerts,
        [
          {
            "messageKey": "unknown",
            "speechKey": "unknown",
            "severity": "info",
            "durationMs": 18000.0,
            "dueMs": 2000.0,
          },
        ],
      )
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(locale, "unknown", None), Some(text))
      run.log(3000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

[("en", "Dancing Green", "N"), ("ko", "댄싱 그린", "북")]->Array.forEach(((
  language,
  name,
  text,
)) =>
  checkAsync(
    "r5s",
    `recovers Pose forecasts and subsequent Hustle guidance in ${Driver.text(language)}`,
    async () => {
      let run = driver()
      run.log(1000.0, Input.action("A770", {...boss, name}, None))->ignore
      equal(remaining(run, "/middle-4424"), Some(14200.0))
      let right =
        Input.cast("A775", frog, None, None)->String.slice(~start=0, ~end=-1) ++
          Driver.text(Math.Constants.pi /. 2.0)
      let left =
        Input.cast("A776", frog, None, None)->String.slice(~start=0, ~end=-1) ++
          Driver.text(-.Math.Constants.pi /. 2.0)
      equal(run.log(2000.0, right).alerts, [])
      partial(
        run.log(2100.0, left).alerts,
        [
          {
            "messageKey": "direction",
            "speechKey": "direction",
            "severity": "info",
            "durationMs": 3000.0,
            "dueMs": 2100.0,
            "values": {"dir": "N"},
          },
        ],
      )
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(
          locale,
          "direction",
          Some({values: dict{"dir": ContentRuntime.Text("N")}}),
        ),
        Some(text),
      )
      run.log(3000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.upcoming(), [])
      partial(run.log(4000.0, right).alerts, [{"messageKey": "unknown"}])
      equal(run.failures, [])
    },
  )
)

check("r5s", "a second Flip with the same formation applies to a new Twist", () => {
  let run = driver()
  run.log(100.0, cast("A780"))->ignore
  partial(run.log(200.0, cast("A728")).alerts, [{"messageKey": "twist.roleGroup"}])
  partial(run.log(300.0, cast("A735")).alerts, [{"messageKey": "twist.unknown"}])
  run.log(400.0, cast("A780"))->ignore
  partial(run.log(500.0, cast("A735")).alerts, [{"messageKey": "twist.roleGroup"}])
  partial(run.log(600.0, cast("A728")).alerts, [{"messageKey": "twist.unknown"}])
})

[
  ("A728", "W", 2.0),
  ("A4DC", "E", 2.0),
  ("A4DD", "W", 3.0),
  ("A733", "E", 3.0),
  ("A739", "W", 4.0),
  ("A4E0", "E", 4.0),
]->Array.forEach(((id, direction, hits)) =>
  check("r5s", "shares the latest Flip across Twist variants " ++ id, () => {
    let run = driver()
    run.log(100.0, cast("A781"))->ignore
    partial(run.log(200.0, cast("A780")).alerts, [{"messageKey": "stored.roleGroup"}])
    equal(run.log(300.0, Input.cast(id, frog, None, None)).alerts, [])
    partial(
      run.log(400.0, cast(id)).alerts,
      [{"messageKey": "twist.roleGroup", "values": {"direction": direction, "hits": hits}}],
    )
    partial(run.log(500.0, cast("A735")).alerts, [{"messageKey": "twist.unknown"}])
    run.log(600.0, cast("A781"))->ignore
    run.log(700.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
    partial(run.log(800.0, cast(id)).alerts, [{"messageKey": "twist.unknown"}])
  })
)

checkAsync(
  "r5s",
  "consumes the stored side on the next Twist and renders its localized instruction",
  async () => {
    let run = driver()
    partial(run.log(100.0, cast("A781")).alerts, [{"messageKey": "stored.lightParty"}])
    let alert = EncounterScenario.at(run.log(200.0, cast("A735")).alerts, 0)
    partial(
      alert,
      {
        "messageKey": "twist.lightParty",
        "durationMs": 10000.0,
        "dueMs": 200.0,
        "values": {"direction": "E", "hits": 3.0},
      },
    )
    let locale = await ContentRuntime.createI18n("ko", registration.catalogs)
    equal(
      translatedMessage(locale, alert.messageKey, Some({values: ?renderValues(alert)})),
      Some("동 시작 (3번 공격) => 힐러 그룹"),
    )
    partial(run.log(300.0, cast("A4DF")).alerts, [{"messageKey": "twist.unknown"}])
  },
)

check("r5s", "uses the original cleanse and bait warning times in both Disco sections", () => {
  let run = driver()
  run.log(100.0, cast("A756"))->ignore
  partial(
    run.log(200.0, Input.gain("116D", boss, player, Some("00"), Some(23.5))).alerts,
    [{"messageKey": "shortBurn", "durationMs": 7000.0}],
  )
  equal(run.tick(18699.0).alerts, [])
  partial(run.tick(18700.0).alerts, [{"messageKey": "cleanse", "countdownMs": 5000.0}])
  run.log(30000.0, cast("A756"))->ignore
  partial(
    run.log(30100.0, Input.gain("116D", boss, player, Some("00"), Some(9.0))).alerts,
    [{"messageKey": "cleanse", "durationMs": 9000.0}],
  )
  equal(run.tick(41099.0).alerts, [])
  partial(run.tick(41100.0).alerts, [{"messageKey": "bait", "durationMs": 8000.0}])
})

[
  (23.5, "shortBurn", 7000.0, "cleanse", 18500.0),
  (31.5, "longBurn", 7000.0, "cleanse", 26500.0),
  (9.0, "cleanse", 9000.0, "bait", 11000.0),
  (19.0, "bait", 9000.0, "cleanse", 11000.0),
]->Array.forEach(((seconds, early, earlyDuration, late, delay)) =>
  check("r5s", `recovers ${Driver.text(seconds)}-second Burn advice without Disco history`, () => {
    let run = driver()
    equal(run.log(100.0, Input.gain("116D", boss, other, Some("00"), Some(seconds))).alerts, [])
    partial(
      run.log(200.0, Input.gain("116D", boss, player, Some("00"), Some(seconds))).alerts,
      [{"messageKey": early, "dueMs": 200.0, "durationMs": earlyDuration}],
    )
    equal(run.tick(200.0 +. delay -. 1.0).alerts, [])
    partial(run.tick(200.0 +. delay).alerts, [{"messageKey": late, "dueMs": 200.0 +. delay}])
    equal(run.tick(40000.0).alerts, [])
  })
)

[
  ("en", "Bait Frog", "Cleanse in spotlight"),
  ("ko", "개구리 유도", "스포트라이트에 서기"),
]->Array.forEach(((language, early, late)) =>
  checkAsync(
    "r5s",
    `renders recovered second Disco advice in ${Driver.text(
        language,
      )} after its first observed cast`,
    async () => {
      let run = driver()
      run.log(100.0, cast("A756"))->ignore
      let first = EncounterScenario.at(
        run.log(200.0, Input.gain("116D", boss, player, Some("00"), Some(19.0))).alerts,
        0,
      )
      let second = EncounterScenario.at(run.tick(11200.0).alerts, 0)
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(locale, first.messageKey, None), Some(early))
      equal(translated(locale, second.messageKey, None), Some(late))
    },
  )
)

check(
  "r5s",
  "keeps the Wavelength groups independent and reminds five seconds before expiry",
  () => {
    let run = driver()
    run.log(100.0, Input.gain("116E", boss, other, Some("00"), Some(40.5)))->ignore
    run.log(200.0, Input.gain("116F", boss, other, Some("00"), Some(45.5)))->ignore
    partial(
      run.log(300.0, Input.gain("116E", boss, player, Some("00"), Some(25.5))).alerts,
      [{"messageKey": "mergeOrder.first", "durationMs": 25500.0}],
    )
    partial(
      run.log(400.0, Input.gain("116F", boss, player, Some("00"), Some(30.5))).alerts,
      [{"messageKey": "mergeOrder.second", "durationMs": 30500.0}],
    )
    equal(run.tick(20799.0).alerts, [])
    partial(run.tick(20800.0).alerts, [{"messageKey": "merge", "dueMs": 20800.0}])
    equal(run.tick(25899.0).alerts, [])
    partial(run.tick(25900.0).alerts, [{"messageKey": "merge", "dueMs": 25900.0}])
  },
)

[
  ("116F", 45.5, "fourth"),
  ("116F", 43.0, "fourth"),
  ("116F", 30.5, "second"),
  ("116F", 28.0, "second"),
  ("116F", 20.5, "first"),
  ("116F", 18.0, "first"),
  ("116F", 25.5, "third"),
  ("116F", 23.0, "third"),
  ("116E", 40.5, "third"),
  ("116E", 38.0, "third"),
  ("116E", 30.5, "fourth"),
  ("116E", 28.0, "fourth"),
  ("116E", 25.5, "unknown"),
  ("116E", 23.0, "unknown"),
]->Array.forEach(((effect, seconds, order)) =>
  check(
    "r5s",
    `recovers ${Driver.text(effect)} at ${Driver.text(seconds)} seconds as ${Driver.text(
        order,
      )} without a prefix`,
    () => {
      let run = driver()
      partial(
        run.log(100.0, Input.gain(effect, boss, player, Some("00"), Some(seconds))).alerts,
        [
          {
            "messageKey": `mergeOrder.${Driver.text(order)}`,
            "durationMs": seconds *. 1000.0,
            "dueMs": 100.0,
          },
        ],
      )
      let dueMs = 100.0 +. seconds *. 1000.0 -. 5000.0
      equal(run.tick(dueMs -. 1.0).alerts, [])
      partial(run.tick(dueMs).alerts, [{"messageKey": "merge", "dueMs": dueMs}])
    },
  )
)

[(40.5, 25.5, 30.5), (38.0, 23.0, 28.0)]->Array.forEach(((long, short, last)) =>
  check(
    "r5s",
    `uses observed Alpha order for the equal ${Driver.text(short)}-second durations`,
    () => {
      let run = driver()
      run.log(100.0, Input.gain("116E", boss, other, Some("00"), Some(long)))->ignore
      partial(
        run.log(200.0, Input.gain("116E", boss, player, Some("00"), Some(short))).alerts,
        [{"messageKey": "mergeOrder.first"}],
      )
      partial(
        run.log(300.0, Input.gain("116E", boss, player, Some("00"), Some(short))).alerts,
        [{"messageKey": "mergeOrder.second"}],
      )
      partial(
        run.log(400.0, Input.gain("116E", boss, player, Some("00"), Some(last))).alerts,
        [{"messageKey": "mergeOrder.fourth"}],
      )
      partial(
        run.log(500.0, Input.gain("116E", boss, player, Some("00"), Some(short))).alerts,
        [{"messageKey": "mergeOrder.unknown"}],
      )
    },
  )
)

check("r5s", "does not retain Alpha order or a reminder across a wipe", () => {
  let run = driver()
  run.log(100.0, Input.gain("116E", boss, player, Some("00"), Some(40.5)))->ignore
  run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  partial(
    run.log(300.0, Input.gain("116E", boss, player, Some("00"), Some(23.0))).alerts,
    [{"messageKey": "mergeOrder.unknown"}],
  )
  partial(run.tick(18300.0).alerts, [{"messageKey": "merge"}])
  equal(run.tick(35600.0).alerts, [])
})

[("A76A", 23000.0), ("A390", 18000.0)]->Array.forEach(((abilityId, durationMs)) =>
  check("r5s", `preserves eight directions for ${abilityId} and consumes them`, () => {
    let run = driver()
    let ids = ["A70C", "A70A", "A70D", "A70B", "A70B", "A70D", "A70A", "A70C"]
    ids->Array.forEachWithIndex(
      (id, ordinal) => {
        let index = Int.toFloat(ordinal)
        equal(run.log(100.0 +. index, Input.cast(id, frog, None, None)).alerts, [])
      },
    )
    partial(
      run.log(200.0, cast(abilityId)).alerts,
      [
        {
          "messageKey": "dance",
          "durationMs": durationMs,
          "values": {
            "d1": "W",
            "d2": "N",
            "d3": "E",
            "d4": "S",
            "d5": "S",
            "d6": "E",
            "d7": "N",
            "d8": "W",
          },
        },
      ],
    )
    partial(run.log(300.0, cast("A76A")).alerts, [{"messageKey": "unknown", "durationMs": 23000.0}])
  })
)

["cast", "action", "pull", "pull and cast"]->Array.forEach(observation =>
  check("r5s", `resolves all Hustle waves after observing ${observation}`, () => {
    let run = driver()
    if observation->String.startsWith("pull") {
      run.log(0.0, "260 104:1:0:1:1")->ignore
      run.log(1.0, "260 104:1:1:1:1")->ignore
    }
    run.log(335000.0, cast("A778"))->ignore
    run.log(335200.0, Input.action("A778", boss, None))->ignore
    run.log(345100.0, Input.action("A778", boss, None))->ignore
    if observation != "pull" {
      run.log(
        428200.0,
        observation == "action" ? Input.action("A770", boss, None) : cast("A770"),
      )->ignore
    }
    let right =
      Input.cast("A775", frog, None, None)->String.slice(~start=0, ~end=-1) ++
        Driver.text(Math.Constants.pi /. 2.0)
    let left =
      Input.cast("A776", frog, None, None)->String.slice(~start=0, ~end=-1) ++
        Driver.text(-.Math.Constants.pi /. 2.0)
    let waves = [
      {"atMs": 450000.0, "casts": [right, left]},
      {"atMs": 454000.0, "casts": [right, left]},
      {"atMs": 458000.0, "casts": [cast("A724")]},
      {"atMs": 500000.0, "casts": [right, cast("A725"), left]},
    ]
    let alerts = waves->Array.mapWithIndex(
      (wave, ordinal) => {
        let atMs = wave["atMs"]
        let casts = wave["casts"]
        let index = Int.toFloat(ordinal)
        if index == 3.0 {
          run.log(479400.0, Input.action("A778", boss, None))->ignore
          run.log(495200.0, Input.action("A778", boss, None))->ignore
        }
        casts
        ->Array.mapWithIndex(
          (line, castIndex) => run.log(atMs +. Int.toFloat(castIndex), line).alerts,
        )
        ->Array.flat
      },
    )
    equal(
      alerts->Array.map(
        wave =>
          wave->Array.map(
            alert => renderValues(alert)->Option.flatMap(values => values->Dict.get("dir")),
          ),
      ),
      [["N"], ["N"], ["W"], ["NNE"]]->Array.map(
        wave => wave->Array.map(dir => Some(ContentRuntime.Text(dir))),
      ),
    )
  })
)

[
  (0.0, 1.0, 2.0),
  (0.0, 2.0, 1.0),
  (1.0, 0.0, 2.0),
  (1.0, 2.0, 0.0),
  (2.0, 0.0, 1.0),
  (2.0, 1.0, 0.0),
]->Array.forEach(((first, second, third)) =>
  check(
    "r5s",
    `recovers the final Hustle for arrival order ${Driver.text(first)},${Driver.text(
        second,
      )},${Driver.text(third)}`,
    () => {
      let run = driver()
      let casts = [
        Input.cast("A775", frog, None, None)->String.slice(~start=0, ~end=-1) ++
          Driver.text(Math.Constants.pi /. 2.0),
        cast("A725"),
        Input.cast("A776", frog, None, None)->String.slice(~start=0, ~end=-1) ++
          Driver.text(-.Math.Constants.pi /. 2.0),
      ]
      run.log(90.0, Input.action("A770", boss, None))->ignore
      run.log(100.0, Input.action("A778", boss, None))->ignore
      equal(run.log(200.0, EncounterScenario.at(casts, Int.fromFloat(first))).alerts, [])
      run.log(210.0, cast("A778"))->ignore
      run.log(220.0, Input.action("A770", boss, None))->ignore
      equal(run.log(300.0, EncounterScenario.at(casts, Int.fromFloat(second))).alerts, [])
      run.log(310.0, Input.action("A778", boss, None))->ignore
      partial(
        run.log(400.0, EncounterScenario.at(casts, Int.fromFloat(third))).alerts,
        [{"messageKey": "direction", "dueMs": 400.0, "values": {"dir": "NNE"}}],
      )
      run.log(500.0, Input.action("A778", boss, None))->ignore
      equal(
        casts
        ->Array.mapWithIndex((line, index) => run.log(600.0 +. Int.toFloat(index), line).alerts)
        ->Array.flat,
        [],
      )
    },
  )
)

check(
  "r5s",
  "discards an incomplete earlier Hustle when Back-up Dance proves the final wave",
  () => {
    let run = driver()
    run.log(100.0, Input.action("A770", boss, None))->ignore
    equal(remaining(run, "/frogtourage-4475"), Some(19300.0))
    let right =
      Input.cast("A775", frog, None, None)->String.slice(~start=0, ~end=-1) ++
        Driver.text(Math.Constants.pi /. 2.0)
    let left =
      Input.cast("A776", frog, None, None)->String.slice(~start=0, ~end=-1) ++
        Driver.text(-.Math.Constants.pi /. 2.0)
    equal(run.log(200.0, right).alerts, [])
    run.log(300.0, cast("A778"))->ignore
    equal(run.log(400.0, right).alerts, [])
    equal(run.log(500.0, left).alerts, [])
    partial(
      run.log(600.0, cast("A725")).alerts,
      [{"messageKey": "direction", "values": {"dir": "NNE"}}],
    )
  },
)

[("en", "Unknown"), ("ko", "알 수 없음")]->Array.forEach(((language, text)) =>
  checkAsync(
    "r5s",
    `keeps cut-start Hustle unknown in ${Driver.text(language)} and clears progress on wipe`,
    async () => {
      let run = driver()
      run.log(50.0, Input.action("A778", boss, None))->ignore
      let alert = EncounterScenario.at(run.log(100.0, cast("A725")).alerts, 0)
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(locale, alert.messageKey, None), Some(text))
      equal(run.log(200.0, Input.cast("A775", frog, None, None)).alerts, [])
      run.log(300.0, Input.action("A778", boss, None))->ignore
      run.log(400.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      partial(run.log(500.0, cast("A725")).alerts, [{"messageKey": "unknown"}])
    },
  )
)

let removeDebuff = effect =>
  `StatusRemove 1E:${effect}:Effect:0.00:40000001:Dancing Green:10FF0001:Player:00:50000:50000`

[(23.5, 18700.0), (31.5, 26700.0), (19.0, 11200.0)]->Array.forEach(((seconds, dueMs)) =>
  check("r5s", `skips the cleanse after removing a ${Driver.text(seconds)}s burn`, () => {
    let run = driver()
    run.log(200.0, Input.gain("116D", boss, player, Some("00"), Some(seconds)))->ignore
    run.log(8000.0, removeDebuff("116D"))->ignore
    equal(run.tick(dueMs).alerts, [])
  })
)

check("r5s", "still baits the frog after cleansing the short second Disco burn", () => {
  let run = driver()
  run.log(200.0, Input.gain("116D", boss, player, Some("00"), Some(9.0)))->ignore
  run.log(8000.0, removeDebuff("116D"))->ignore
  partial(run.tick(11200.0).alerts, [{"messageKey": "bait", "dueMs": 11200.0}])
})

["116E", "116F"]->Array.forEach(effect =>
  check("r5s", `drops the merge reminder when ${effect} resolves early`, () => {
    let run = driver()
    run.log(200.0, Input.gain(effect, boss, player, Some("00"), Some(30.5)))->ignore
    run.log(24000.0, removeDebuff(effect))->ignore
    equal(run.tick(25700.0).alerts, [])
  })
)

check("r5s", "replaces a pending frog bait when a new burn changes the sequence", () => {
  let run = driver()
  run.log(200.0, Input.gain("116D", boss, player, Some("00"), Some(9.0)))->ignore
  run.log(8000.0, removeDebuff("116D"))->ignore
  run.log(9000.0, Input.gain("116D", boss, player, Some("00"), Some(23.5)))->ignore
  equal(run.tick(11200.0).alerts, [])
  partial(run.tick(27500.0).alerts, [{"messageKey": "cleanse", "countdownMs": 5000.0}])
})

check("r5s", "Deep Cut counts both markers even when their targets coincide", () => {
  let run = driver()
  equal(run.log(100.0, deepCutMarker(player.id)).alerts, [])
  partial(
    run.log(200.0, deepCutMarker(player.id)).alerts,
    [{"messageKey": "global.tankCleaveOnYou"}],
  )
  equal(run.log(300.0, deepCutMarker(other.id)).alerts, [])
})

check("r5s", "recovers a full Hustle wave during the unknown warning cooldown", () => {
  let run = driver()
  partial(run.log(100.0, cast("A725")).alerts, [{"messageKey": "unknown"}])
  equal(run.log(150.0, cast("A725")).alerts, [])
  run.log(200.0, Input.action("A770", boss, None))->ignore
  let right =
    Input.cast("A775", frog, None, None)->String.slice(~start=0, ~end=-1) ++
      Driver.text(Math.Constants.pi /. 2.0)
  let left =
    Input.cast("A776", frog, None, None)->String.slice(~start=0, ~end=-1) ++
      Driver.text(-.Math.Constants.pi /. 2.0)
  equal(run.log(300.0, right).alerts, [])
  partial(run.log(400.0, left).alerts, [{"messageKey": "direction", "values": {"dir": "N"}}])
})
