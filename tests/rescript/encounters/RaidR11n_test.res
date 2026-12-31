open EncounterTimelineScenario
let entry = registration("dt-raid-r11n")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "The Tyrant"}
let driver = () => {
  let run = createDriver(registration, "r11n", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "52C"}))->ignore
  run
}
["The Tyrant", "더 타이런트"]->Array.forEach(name =>
  checkAsync(
    "r11n",
    `recovers from the unique Domination Trophy action (${name}) and retains later guidance`,
    async () => {
      let run = driver()
      let source: Input.actor = {...boss, name}
      equal(run.upcoming(), [])
      run.log(1000.0, Input.action("B7BA", source, None))->ignore
      equal(remaining(run, "/dance-of-domination-x8-1534"), Some(10700.0))
      equal(run.session.alerts, [])
      run.log(1200.0, "263 107:40000002:B7B9:100:100:0:0")->ignore
      run.log(1300.0, "263 107:40000003:B7B9:100:100:0:1.5707963267948966")->ignore
      run.log(1400.0, "263 107:40000004:B7B9:100:100:0:-1.5707963267948966")->ignore
      run.log(1500.0, Input.cast("B7B9", source, None, None))->ignore
      equal(run.tick(1999.0).alerts, [])
      let alert = EncounterScenario.at(run.tick(2000.0).alerts, 0)
      partial(
        alert,
        {
          "messageKey": "northSouth",
          "speechKey": "northSouth",
          "dueMs": 2000.0,
          "durationMs": 3000.0,
        },
      )
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, "northSouth", Some({language: "en"})), Some("Go N/S Mid"))
      equal(
        translatedMessage(i18n, "northSouth", Some({language: "ko"})),
        Some("남/북 중간으로"),
      )
    },
  )
)

check(
  "r11n",
  "does not select an occurrence from recurring Trophy Weapons or an unrelated source",
  () => {
    let run = driver()
    run.log(100.0, Input.action("B3CC", boss, None))->ignore
    run.log(200.0, Input.action("B7BA", {...boss, name: "Other"}, None))->ignore
    equal(run.upcoming(), [])
  },
)

check(
  "r11n",
  "does not rewind a later recovered timeline on an old Domination Trophy action",
  () => {
    let run = driver()
    run.log(1000.0, Input.action("B3F3", boss, None))->ignore
    run.tick(1100.0)->ignore
    let before = run.upcoming()
    run.log(1100.0, Input.action("B7BA", boss, None))->ignore
    equal(run.upcoming(), before)
  },
)

check("r11n", "recovers the clock without inventing missing Domination headings", () => {
  let run = driver()
  run.log(1000.0, Input.action("B7BA", boss, None))->ignore
  run.log(1500.0, Input.cast("B7B9", boss, None, None))->ignore
  partial(run.tick(2000.0).alerts, [{"messageKey": "unknownAvoid", "dueMs": 2000.0}])
})

["The Tyrant", "더 타이런트"]->Array.forEach(name =>
  check(
    "r11n",
    `recovers at Flatliner (${name}) without replaying its earlier knockback warning`,
    () => {
      let run = driver()
      let source: Input.actor = {...boss, name}
      run.log(1000.0, Input.action("B3E8", source, None))->ignore
      equal(remaining(run, "/flatliner-split-3320"), Some(2000.0))
      equal(run.session.alerts, [])
      partial(
        run.log(4000.0, Input.cast("B3E9", source, None, None)).alerts,
        [{"messageKey": "puddles", "speechKey": "puddles", "dueMs": 4000.0}],
      )
    },
  )
)

checkAsync(
  "r11n",
  "follows the trophy tether chain in execution order even if links arrive out of order",
  async () => {
    let run = driver()
    run.log(100.0, Input.cast("B3CC", boss, None, None))->ignore
    run.log(110.0, "273 111:40000002:0197:11D2:0:0:0")->ignore
    run.log(120.0, "273 111:40000003:0197:11D3:0:0:0")->ignore
    run.log(130.0, "273 111:40000004:0197:11D1:0:0:0")->ignore
    run.log(
      140.0,
      "Tether 23:40000003:Weapon:40000004:Weapon:0000:0000:00F9:00000000:0000:0000",
    )->ignore
    run.log(
      150.0,
      "Tether 23:40000001:The Tyrant:40000002:Weapon:0000:0000:00F9:00000000:0000:0000",
    )->ignore
    run.log(
      160.0,
      "Tether 23:40000002:Weapon:40000003:Weapon:0000:0000:00F9:00000000:0000:0000",
    )->ignore
    let frame = run.log(170.0, Input.cast("B3CD", boss, None, None))
    partial(
      frame.alerts,
      [
        {
          "messageKey": "combo",
          "durationMs": 15000.0,
          "values": {"first": "axe", "second": "scythe", "third": "sword"},
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    let alert = EncounterScenario.at(frame.alerts, 0)
    if alert.speechKey == None {
      JsError.throwWithMessage("Expected a spoken weapon order")
    }
    [
      ("en", "Out => In => Intercards"),
      ("ko", "밖으로 => 안으로 => 대각선"),
    ]->Array.forEach(((language, text)) => {
      equal(
        translatedMessage(i18n, alert.messageKey, Some({language, values: ?renderValues(alert)})),
        Some(text),
      )
      equal(
        translatedMessage(
          i18n,
          alert.speechKey->Option.getOrThrow,
          Some({language, values: ?renderValues(alert)}),
        ),
        Some(text),
      )
    })
  },
)

check("r11n", "delays an Ultimate Trophy weapon announcement by 2.4 seconds", () => {
  let run = driver()
  run.log(100.0, Input.cast("B7EB", boss, None, None))->ignore
  run.log(200.0, "273 111:40000002:0197:11D1:0:0:0")->ignore
  equal(run.tick(2599.0).alerts, [])
  partial(run.tick(2600.0).alerts, [{"messageKey": "next.sword", "dueMs": 2600.0}])
})

["B7EB", "B7EC"]->Array.forEach(id =>
  checkAsync("r11n", `recovers Ultimate Trophy advice from the ${id} action`, async () => {
    let run = driver()
    equal(run.log(100.0, Input.action(id, boss, None)).alerts, [])
    run.log(200.0, "273 111:40000002:0197:11D1:0:0:0")->ignore
    run.log(300.0, Input.action(id, boss, None))->ignore
    equal(run.tick(2599.0).alerts, [])
    let alert = EncounterScenario.at(run.tick(2600.0).alerts, 0)
    partial(
      alert,
      {
        "messageKey": "next.sword",
        "speechKey": "next.sword",
        "dueMs": 2600.0,
        "severity": "alert",
        "durationMs": 3000.0,
      },
    )
    let locale = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(translatedMessage(locale, "next.sword", Some({language: "en"})), Some("Intercards next"))
    equal(
      translatedMessage(locale, "next.sword", Some({language: "ko"})),
      Some("다음 대각선으로"),
    )
    equal(run.log(2700.0, Input.cast("B3CD", boss, None, None)).alerts, [])
    equal(run.failures, [])
  })
)

check("r11n", "cancels a recovered Trophy warning on wipe and requires new phase evidence", () => {
  let run = driver()
  run.log(100.0, Input.action("B7EC", boss, None))->ignore
  run.log(200.0, "273 111:40000002:0197:11D1:0:0:0")->ignore
  run.log(300.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(run.tick(2600.0).alerts, [])
  run.log(2700.0, "273 111:40000003:0197:11D2:0:0:0")->ignore
  equal(run.tick(5100.0).alerts, [])
  partial(
    run.log(5200.0, Input.cast("B3CD", boss, None, None)).alerts,
    [{"messageKey": "unknown", "dueMs": 5200.0}],
  )
})

check("r11n", "does not replay earlier weapon models when Trophy progress is recovered", () => {
  let run = driver()
  run.log(100.0, "273 111:40000002:0197:11D2:0:0:0")->ignore
  run.log(200.0, Input.action("B7EB", boss, None))->ignore
  equal(run.tick(2600.0).alerts, [])
  equal(run.upcoming(), [])
})

check("r11n", "does not recover Trophy progress from an unrelated actor", () => {
  let run = driver()
  run.log(100.0, Input.action("B7EC", {id: "40000002", name: "Other"}, None))->ignore
  run.log(200.0, "273 111:40000003:0197:11D1:0:0:0")->ignore
  equal(run.tick(2600.0).alerts, [])
  partial(
    run.log(2700.0, Input.cast("B3CD", boss, None, None)).alerts,
    [{"messageKey": "unknown", "dueMs": 2700.0}],
  )
})

check("r11n", "corrects the repeating clock on the next center teleport", () => {
  let run = driver()
  run.log(1000.0, Input.action("B3F3", boss, None))->ignore
  run.tick(50000.0)->ignore
  let frame =
    timelineFrame(run.log(160000.0, Input.action("B3B4", boss, None)))->Option.getOrThrow(
      ~message="Missing raid timeline",
    )
  equal(frame.TimelineState.timelineError, None)
  equal(frame.TimelineState.loops->Array.get(0)->Option.map(item => item.iteration), Some(0))
  equal(frame.TimelineState.clocks->Array.some(({originMs}) => originMs == 49600.0), true)
})

check("r11n", "does not infer a weapon order from unrelated tethers", () => {
  let run = driver()
  [
    (1.0, "40000002", "40000003"),
    (2.0, "40000003", "40000004"),
    (3.0, "40000004", "40000005"),
  ]->Array.forEach(((index, source, target)) => {
    run.log(
      index *. 100.0,
      `Tether 23:${Driver.text(source)}:Weapon:${Driver.text(
          target,
        )}:Weapon:0000:0000:00F9:00000000:0000:0000`,
    )->ignore
  })
  partial(
    run.log(400.0, Input.cast("B3CD", boss, None, None)).alerts,
    [{"messageKey": "unknown", "dueMs": 400.0}],
  )
})

[
  (
    "40000004",
    "combo",
    Some(
      dict{
        "first": ContentRuntime.Text("axe"),
        "second": Text("unknown"),
        "third": Text("unknown"),
      },
    ),
  ),
  ("40000002", "unknown", None),
]->Array.forEach(((third, key, values)) =>
  check("r11n", `requires a non-cyclic weapon chain ending at ${Driver.text(third)}`, () => {
    let run = driver()
    run.log(100.0, "273 111:40000002:0197:11D2:0:0:0")->ignore
    run.log(
      200.0,
      "Tether 23:40000001:The Tyrant:40000002:Weapon:0000:0000:00F9:00000000:0000:0000",
    )->ignore
    run.log(
      300.0,
      "Tether 23:40000002:Weapon:40000003:Weapon:0000:0000:00F9:00000000:0000:0000",
    )->ignore
    run.log(
      400.0,
      `Tether 23:40000003:Weapon:${Driver.text(third)}:Weapon:0000:0000:00F9:00000000:0000:0000`,
    )->ignore
    let alert = EncounterScenario.at(run.log(500.0, Input.cast("B3CD", boss, None, None)).alerts, 0)
    partial(alert, {"messageKey": key, "dueMs": 500.0, "durationMs": 15000.0})
    equal(renderValues(alert), values)
    run.log(600.0, Input.cast("B3CC", boss, None, None))->ignore
    partial(
      run.log(700.0, Input.cast("B3CD", boss, None, None)).alerts,
      [{"messageKey": "unknown", "dueMs": 700.0}],
    )
  })
)

[
  (
    "B3DA",
    "one-and-only-castbar-2469",
    10100.0,
    "B3DC",
    7000.0,
    "global.aoe",
    "AoE",
    "전체 공격",
  ),
  (
    "B3F3",
    "arcadion-avalanche-platform-toss-4126",
    9400.0,
    "B3F4",
    6000.0,
    "south",
    "South",
    "남쪽",
  ),
]->Array.forEach(((anchor, row, remainingMs, cast, dueMs, key, english, korean)) =>
  checkAsync(
    "r11n",
    `preserves the delayed follow-up after ${Driver.text(anchor)} recovery`,
    async () => {
      let run = driver()
      run.log(1000.0, Input.action(anchor, boss, None))->ignore
      equal(remaining(run, `/${Driver.text(row)}`), Some(remainingMs))
      run.log(
        2000.0,
        `StartsCasting 14:40000001:The Tyrant:${Driver.text(cast)}:Action:E0000000::10.00:0:0:0:0`,
      )->ignore
      equal(run.tick(dueMs -. 1.0).alerts, [])
      partial(
        run.tick(dueMs).alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "dueMs": dueMs,
            "durationMs": 3000.0,
            "severity": "info",
          },
        ],
      )
      let locale = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(locale, key, Some({language: "en"})), Some(english))
      equal(translatedMessage(locale, key, Some({language: "ko"})), Some(korean))
      run.log(
        dueMs +. 100.0,
        `StartsCasting 14:40000001:The Tyrant:${Driver.text(cast)}:Action:E0000000::10.00:0:0:0:0`,
      )->ignore
      run.log(dueMs +. 200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.tick(dueMs +. 10000.0).alerts, [])
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

check("r11n", "Domination consumes the headings even when they precede the cast", () => {
  let run = driver()
  run.log(100.0, "263 107:40000002:B7B9:100:100:0:0")->ignore
  run.log(200.0, Input.cast("B7B9", boss, None, None))->ignore
  partial(run.tick(700.0).alerts, [{"messageKey": "northSouth"}])
  run.log(1600.0, Input.cast("B7B9", boss, None, None))->ignore
  partial(run.tick(2100.0).alerts, [{"messageKey": "unknownAvoid"}])
})

[
  ("tank on self", 19, "10000001:Player", "global.stackOnYou", "alert"),
  ("tank on another", 19, "10000002:Other", "global.stackOnPlayer", "info"),
  ("healer on another", 24, "10000002:Other", "global.stackOnPlayer", "alert"),
  ("dps on another", 23, "10000002:Other", "global.stackOnPlayer", "alert"),
]->Array.forEach(((label, job, target, key, level)) =>
  check("r11n", "Massive Meteor priority for " ++ label, () => {
    let run = driver()
    run.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    run.log(2.0, "261 105:Change:10000001:Job:" ++ Int.toString(job))->ignore
    partial(
      run.log(100.0, "TargetIcon 1B:" ++ target ++ ":0000:0000:013E:0000:0000:0000").alerts,
      [{"messageKey": key, "severity": level, "dueMs": 100.0}],
    )
  })
)
