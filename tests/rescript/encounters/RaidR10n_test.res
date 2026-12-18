open EncounterTimelineScenario
let entry = registration("dt-raid-r10n")
let registration = entry
let red: Input.actor = {id: "40000001", name: "Red Hot"}
let driver = (~logLanguage="en", ()) => {
  let run = createDriver(registration, "r10n", Some(logLanguage), None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "52A"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": "10000001",
      "playerName": "Player",
      "job": 24.0,
    }),
  )->ignore
  run
}
[
  ("en", "Red Hot", "Bait Fire cone from S"),
  ("ko", "레드 핫", "남에서 오는 불 부채꼴 유도"),
]->Array.forEach(((language, name, text)) =>
  checkAsync("r10n", `recovers both forecast and Snaking advice in ${language}`, async () => {
    let run = driver(~logLanguage=language, ())
    run.log(1000.0, Input.action("B5A1", {...red, name}, None))->ignore
    equal(remaining(run, "/untargetable-49"), Some(800.0))
    let alert = EncounterScenario.at(
      run.log(1200.0, "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000").alerts,
      0,
    )
    partial(
      alert,
      {
        "messageKey": "snake",
        "speechKey": "snake",
        "severity": "info",
        "dueMs": 1200.0,
        "durationMs": 3000.0,
        "values": {"element": "fire", "dir": "S"},
      },
    )
    let locale = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(translatedMessage(locale, "snake", Some({values: ?renderValues(alert)})), Some(text))
    run.log(1300.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
    equal(run.upcoming(), [])
    equal(run.failures, [])
  })
)

[
  ("absent", "", false),
  ("blank", ":", false),
  ("zero", ":0000:0000:0000", false),
  ("another player", ":10000002:0000:0000", false),
  ("local player", ":10000001:0000:0000", true),
  ("padded local player", ":0010000001:0000:0000", true),
]->Array.forEach(((label, suffix, expected)) =>
  check("r10n", `only calls Cutback Blaze for the local player when data0 is ${label}`, () => {
    let run = driver()
    let marker = "TargetIcon 1B:40000001:Red Hot:0000:0000:0298"
    let {alerts} = run.log(100.0, marker ++ suffix)
    equal(
      alerts->Array.map(({messageKey, dueMs}) => {"messageKey": messageKey, "dueMs": dueMs}),
      expected ? [{"messageKey": "coneSpread", "dueMs": 100.0}] : [],
    )
  })
)

check("r10n", "uses the payload even when the marker target is the local player", () => {
  let run = driver()
  equal(
    run.log(100.0, "TargetIcon 1B:10000001:Player:0000:0000:0298:10000002:0000:0000").alerts,
    [],
  )
})

check("r10n", "delivers Xtreme Spectacular at cast completion", () => {
  let run = driver()
  run.log(100.0, Input.cast("B5A1", red, None, None))->ignore
  equal(run.tick(1599.0).alerts, [])
  partial(run.tick(1600.0).alerts, [{"messageKey": "spectacular", "dueMs": 1600.0}])
})

[
  ("0296", "fire", "06", ["S", "SW", "W", "middle"]),
  ("0295", "water", "08", ["N", "NE", "E", "middle"]),
  ("0296", "fire", "08", ["S", "SW", "W", "NW"]),
  ("0295", "water", "06", ["N", "NE", "E", "SE"]),
]->Array.forEach(((marker, element, location, directions)) =>
  check(
    "r10n",
    `counts each ${marker} wave once with the observed ${element}/${location} pattern`,
    () => {
      let run = driver()
      run.log(0.0, Input.action("B5A1", red, None))->ignore
      run.log(100.0, `257 101:80000000:00020001:${location}:00:0000`)->ignore
      directions->Array.forEachWithIndex(
        (dir, ordinal) => {
          let index = Int.toFloat(ordinal)
          let at = 200.0 +. index *. 3100.0
          run.log(at, `TargetIcon 1B:10000002:Other:0000:0000:${marker}:0000:0000:0000`)->ignore
          partial(
            run.log(
              at +. 10.0,
              `TargetIcon 1B:10000001:Player:0000:0000:${marker}:0000:0000:0000`,
            ).alerts,
            [{"messageKey": "snake", "values": {"element": element, "dir": dir}}],
          )
          run.log(at +. 20.0, Input.action("B5A1", red, None))->ignore
        },
      )
      partial(
        run.log(13000.0, `TargetIcon 1B:10000001:Player:0000:0000:${marker}:0000:0000:0000`).alerts,
        [{"messageKey": "snake", "values": {"dir": "unknown"}}],
      )
    },
  )
)

check("r10n", "can count from an observed pull without requiring the Spectacular anchor", () => {
  let run = driver()
  run.log(0.0, "260 104:1:0:1:1")->ignore
  run.log(10.0, "260 104:1:1:1:1")->ignore
  partial(
    run.log(100.0, "TargetIcon 1B:10000001:Player:0000:0000:0295:0000:0000:0000").alerts,
    [{"messageKey": "snake", "values": {"element": "water", "dir": "N"}}],
  )
})

[
  ("en", "Bait Fire cone from ???"),
  ("ko", "???에서 오는 불 부채꼴 유도"),
]->Array.forEach(((language, text)) =>
  checkAsync(
    "r10n",
    `keeps immediate personal bait advice with explicit uncertainty in ${language}`,
    async () => {
      let run = driver()
      let alerts = run.log(
        100.0,
        "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000",
      ).alerts
      partial(
        alerts,
        [
          {
            "messageKey": "snake",
            "speechKey": "snake",
            "dueMs": 100.0,
            "durationMs": 3000.0,
            "severity": "info",
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          "snake",
          Some({language, values: ?alertValues(alerts->Array.get(0))}),
        ),
        Some(text),
      )
    },
  )
)

check("r10n", "keeps cut-start rounds unknown even after an old phase action arrives", () => {
  let run = driver()
  let marker = "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000"
  partial(
    run.log(100.0, marker).alerts,
    [{"messageKey": "snake", "values": {"element": "fire", "dir": "unknown"}, "dueMs": 100.0}],
  )
  run.log(200.0, Input.action("B5A1", red, None))->ignore
  partial(run.log(3200.0, marker).alerts, [{"messageKey": "snake", "values": {"dir": "unknown"}}])
})

check("r10n", "resets observed Snaking progress on wipe", () => {
  let run = driver()
  let marker = "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000"
  run.log(0.0, Input.action("B5A1", red, None))->ignore
  run.log(100.0, marker)->ignore
  run.log(200.0, "Director 21:80034E6C:4000000F:52A:00:00:00")->ignore
  partial(run.log(300.0, marker).alerts, [{"messageKey": "snake", "values": {"dir": "unknown"}}])
  run.log(400.0, "Director 21:80034E6C:4000000F:52A:00:00:00")->ignore
  run.log(500.0, Input.action("B5A1", red, None))->ignore
  partial(run.log(600.0, marker).alerts, [{"messageKey": "snake", "values": {"dir": "S"}}])
})

["0296", "0295"]->Array.forEach(marker =>
  check(
    "r10n",
    `does not guess the fourth wave's center assignment without its map effect (${marker})`,
    () => {
      let run = driver()
      run.log(0.0, Input.action("B5A1", red, None))->ignore
      [100.0, 3200.0, 6300.0]->Array.forEach(
        atMs => {
          run.log(atMs, `TargetIcon 1B:10000002:Other:0000:0000:${marker}:0000:0000:0000`)->ignore
        },
      )
      partial(
        run.log(9400.0, `TargetIcon 1B:10000001:Player:0000:0000:${marker}:0000:0000:0000`).alerts,
        [{"messageKey": "snake", "values": {"dir": "unknown"}}],
      )
    },
  )
)

[422500.0, 424100.0]->Array.forEach(at =>
  check("r10n", `resynchronizes the second cycle at ${Driver.text(at)} ms`, () => {
    let run = driver()
    run.log(1000.0, Input.action("B5A1", red, None))->ignore
    let cast = run.log(at, Input.cast("B582", red, None, None))
    equal(timelineFrame(cast)->Option.flatMap(frame => frame.TimelineState.timelineError), None)
    equal(
      timelineFrame(cast)
      ->Option.flatMap(frame => frame.TimelineState.loops->Array.get(0))
      ->Option.map(item => item.iteration),
      Some(1),
    )
    equal(
      timelineFrame(cast)
      ->Option.map(item => item.clocks)
      ->Option.map(values => values->Array.some(({originMs}) => originMs == at -. 2600.0)),
      true,
    )
    let impact = run.log(at +. 4700.0, Input.action("B582", red, None))
    equal(timelineFrame(impact)->Option.flatMap(frame => frame.TimelineState.timelineError), None)
    equal(running(impact), Some(true))
  })
)

[
  "271 10F:40000010:0:00:00:120:100:0",
  "261 105:Change:40000010:PosX:120:PosY:100:PosZ:0",
]->Array.forEach(position =>
  check(
    "r10n",
    `uses complete wave coordinates and drops them for the next unknown tether: ${position}`,
    () => {
      let run = driver()
      run.log(100.0, position)->ignore
      run.log(
        200.0,
        "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000",
      )->ignore
      run.tick(300.0)->ignore
      partial(
        run.log(400.0, "263 107:40000002:B593:100:90:0:0").alerts,
        [{"messageKey": "swell", "values": {"wave": "E", "avoid": "N"}}],
      )
      run.log(
        500.0,
        "Tether 23:40000002:Deep Blue:40000011:Wave:0000:0000:0174:00000000:0000:0000",
      )->ignore
      run.tick(600.0)->ignore
      partial(
        run.log(700.0, "263 107:40000002:B593:100:90:0:0").alerts,
        [{"messageKey": "swellUnknown"}],
      )
    },
  )
)

check("r10n", "does not recover at an ambiguous Sick Swell occurrence", () => {
  let run = driver()
  let frame = run.log(1000.0, Input.action("B590", {id: "40000002", name: "Deep Blue"}, None))
  equal(running(frame), Some(false))
})

[
  "271 10F:40000010:0:00:00:120:100:0",
  "AddCombatant 03:40000010:Wave:0:64:0000:0::0:0:1:1:0:0:0:0:120:100:0:0",
]->Array.forEach(position =>
  check(
    "r10n",
    `accepts the first wave placement arriving during the source's 100 ms delay: ${position}`,
    () => {
      let run = driver()
      run.log(
        100.0,
        "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000",
      )->ignore
      run.log(150.0, position)->ignore
      run.tick(200.0)->ignore
      partial(
        run.log(300.0, "263 107:40000002:B593:100:90:0:0").alerts,
        [{"messageKey": "swell", "dueMs": 300.0, "values": {"wave": "E", "avoid": "N"}}],
      )
      equal(run.failures, [])
    },
  )
)

check("r10n", "does not retain a pending wave observation across wipe", () => {
  let run = driver()
  run.log(
    100.0,
    "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000",
  )->ignore
  run.log(150.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  run.log(180.0, "271 10F:40000010:0:00:00:120:100:0")->ignore
  run.tick(200.0)->ignore
  partial(
    run.log(300.0, "263 107:40000002:B593:100:90:0:0").alerts,
    [{"messageKey": "swellUnknown", "dueMs": 300.0}],
  )
})

[("017D", "baitFire"), ("017C", "baitWater")]->Array.forEach(((id, key)) =>
  check("r10n", `identifies the personal ${id} tether by its source actor`, () => {
    let run = driver()
    partial(
      run.log(
        100.0,
        `Tether 23:10000001:Player:40000001:Boss:0000:0000:${id}:00000000:0000:0000`,
      ).alerts,
      [{"messageKey": key, "dueMs": 100.0, "severity": "info"}],
    )
    equal(
      run.log(
        200.0,
        `Tether 23:10000002:Player:10000001:Player:0000:0000:${id}:00000000:0000:0000`,
      ).alerts,
      [],
    )
  })
)
