open EncounterTimelineScenario
let registration = registration("dt-raid-r9n")
let entry = registration
let player: Input.actor = {id: "10FF0001", name: "Player"}
let driver = (~job=24.0, ()) => {
  let run = createDriver(entry, "r9n", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "528"}))->ignore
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
[
  (106.0, 4200.0, "batInner", "Away from bats W/???", "박쥐 피하기 서/???"),
  (112.0, 9800.0, "batMiddle", "Away from bats W/???/???", "박쥐 피하기 서/???/???"),
]->Array.forEach(((y, deadline, key, en, ko)) =>
  checkAsync(
    "r9n",
    `preserves the known direction in an incomplete ${Driver.text(key)} wave`,
    async () => {
      let run = driver()
      run.log(
        100.0,
        `271 10F:40000010:${Driver.text(-.CompassGeometry.pi /. 2.0)}:00:00:100:${Driver.text(
            y,
          )}:0`,
      )->ignore
      run.log(100.0, "273 111:40000010:0197:11D1:0:0:0")->ignore
      run.log(100.0, "273 111:40000011:0197:11D1:0:0:0")->ignore
      equal(run.tick(deadline -. 1.0).alerts->Array.some(alert => alert.messageKey == key), false)
      let alert = EncounterScenario.at(run.tick(deadline).alerts, 0)
      partial(
        alert,
        {
          "messageKey": key,
          "speechKey": key,
          "dueMs": deadline,
          "severity": "info",
          "values": {"first": "W", "second": "Unknown"},
        },
      )
      let locale = await ContentRuntime.createI18n("en", entry.catalogs)
      equal(
        translatedMessage(locale, key, Some({values: ?renderValues(alert), language: "en"})),
        Some(en),
      )
      equal(
        translatedMessage(locale, key, Some({values: ?renderValues(alert), language: "ko"})),
        Some(ko),
      )
    },
  )
)

check("r9n", "classifies each flail's range from its own position", () => {
  let run = driver()
  equal(run.log(100.0, "263 107:40000010:B33B:90:95:0:0").alerts, [])
  partial(
    run.log(200.0, "263 107:40000011:B33B:115:115:0:0").alerts,
    [
      {
        "messageKey": "flails",
        "values": {"first": "NW", "second": "SE", "range1": "Near", "range2": "Far"},
      },
    ],
  )
  equal(run.log(300.0, "263 107:40000012:B33B:90:95:0:0").alerts, [])
})

check("r9n", "clears delayed bat guidance and an incomplete flail pair on wipe", () => {
  let run = driver()
  run.log(100.0, "273 111:40000010:0197:11D1:0:0:0")->ignore
  run.log(150.0, "263 107:40000010:B33B:90:95:0:0")->ignore
  run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(run.tick(13400.0).alerts, [])
  equal(run.log(14000.0, "263 107:40000011:B33B:115:115:0:0").alerts, [])
  partial(
    run.log(14500.0, "263 107:40000012:B33B:90:95:0:0").alerts,
    [
      {
        "messageKey": "flails",
        "values": {"first": "SE", "second": "NW", "range1": "Far", "range2": "Near"},
      },
    ],
  )
  equal(run.failures, [])
})

check("r9n", "retains Blast Beat timing when bat positions are missing", () => {
  let run = driver()
  run.log(100.0, "273 111:40000010:0197:11D1:0:0:0")->ignore
  equal(run.tick(4199.0).alerts, [])
  partial(
    run.tick(4200.0).alerts,
    [{"messageKey": "avoidBats", "durationMs": 5500.0, "dueMs": 4200.0}],
  )
  partial(
    run.tick(9800.0).alerts,
    [{"messageKey": "avoidBats", "durationMs": 3400.0, "dueMs": 9800.0}],
  )
  partial(
    run.tick(13300.0).alerts,
    [{"messageKey": "middle", "severity": "alert", "durationMs": 3400.0, "dueMs": 13300.0}],
  )
})

check("r9n", "keeps generic bat advice when coordinates do not establish rotation", () => {
  let run = driver()
  ["40000010", "40000011"]->Array.forEach(id => {
    run.log(100.0, `261 105:Change:${Driver.text(id)}:PosX:100:PosY:106:PosZ:0`)->ignore
    run.log(100.0, `273 111:${Driver.text(id)}:0197:11D1:0:0:0`)->ignore
  })
  partial(
    run.tick(4200.0).alerts,
    [{"messageKey": "avoidBats", "severity": "info", "durationMs": 5500.0, "dueMs": 4200.0}],
  )
  equal(run.failures, [])
})

check(
  "r9n",
  "projects both bat rotations, preserves ring deadlines and consumes each wave's evidence",
  () => {
    let run = driver()
    let bats = [
      {
        "id": "40000010",
        "x": 100.0,
        "y": 106.0,
        "headings": [-.CompassGeometry.pi /. 2.0, CompassGeometry.pi /. 2.0],
      },
      {"id": "40000011", "x": 106.0, "y": 100.0, "headings": [CompassGeometry.pi, 0.0]},
      {
        "id": "40000012",
        "x": 100.0,
        "y": 112.0,
        "headings": [CompassGeometry.pi /. 2.0, -.CompassGeometry.pi /. 2.0],
      },
      {"id": "40000013", "x": 112.0, "y": 100.0, "headings": [0.0, CompassGeometry.pi]},
      {"id": "40000014", "x": 88.0, "y": 100.0, "headings": [CompassGeometry.pi, 0.0]},
    ]
    [
      {
        "inner": {"first": "W", "second": "N"},
        "middle": {"first": "E", "second": "S", "third": "N"},
      },
      {
        "inner": {"first": "E", "second": "S"},
        "middle": {"first": "W", "second": "N", "third": "S"},
      },
    ]->Array.forEachWithIndex((expected, ordinal) => {
      let wave = Int.toFloat(ordinal)
      let atMs = 100.0 +. wave *. 20000.0
      bats->Array.forEach(
        bat => {
          let id = bat["id"]
          let x = bat["x"]
          let y = bat["y"]
          let headings = bat["headings"]
          run.log(
            atMs,
            `271 10F:${Driver.text(id)}:${Driver.text(
                EncounterScenario.at(headings, Int.fromFloat(wave)),
              )}:00:00:${Driver.text(x)}:${Driver.text(y)}:0`,
          )->ignore
          run.log(atMs, `273 111:${Driver.text(id)}:0197:11D1:0:0:0`)->ignore
        },
      )
      [
        (
          4100.0,
          Replay.raw({"messageKey": "batInner", "durationMs": 5500.0, "values": expected["inner"]}),
        ),
        (
          9700.0,
          Replay.raw({
            "messageKey": "batMiddle",
            "durationMs": 3400.0,
            "values": expected["middle"],
          }),
        ),
        (13200.0, Replay.raw({"messageKey": "middle", "severity": "alert", "durationMs": 3400.0})),
      ]->Array.forEach(
        ((delayMs, alert)) => {
          equal(run.tick(atMs +. delayMs -. 1.0).alerts, [])
          let actual = run.tick(atMs +. delayMs).alerts
          partial(actual, [alert])
          equal(EncounterScenario.at(actual, 0).dueMs, atMs +. delayMs)
        },
      )
    })
    run.log(40100.0, "273 111:40000099:0197:11D1:0:0:0")->ignore
    partial(run.tick(44200.0).alerts, [{"messageKey": "avoidBats", "dueMs": 44200.0}])
    partial(run.tick(49800.0).alerts, [{"messageKey": "avoidBats", "dueMs": 49800.0}])
    equal(run.failures, [])
  },
)

check("r9n", "warns immediately for Half Moon and distinguishes max melee versions", () => {
  let run = driver()
  let boss: Input.actor = {id: "40000001", name: "Vamp Fatale"}
  partial(
    run.log(100.0, Input.cast("BEB7", boss, None, None)).alerts,
    [{"messageKey": "global.rightThenLeft", "dueMs": 100.0}],
  )
  partial(
    run.log(200.0, Input.cast("BEB8", boss, None, None)).alerts,
    [{"messageKey": "rightMax", "dueMs": 200.0}],
  )
})

["B348", "B362", "B363"]->Array.forEach(abilityId =>
  check("r9n", `${abilityId} preserves the source's personal spread severity and timing`, () => {
    let run = driver()
    let boss: Input.actor = {id: "40000001", name: "Vamp Fatale"}
    partial(
      run.log(100.0, Input.cast(abilityId, boss, Some(player), None)).alerts,
      [
        {
          "messageKey": "global.spread",
          "speechKey": "global.spread",
          "severity": "info",
          "durationMs": 3000.0,
          "dueMs": 100.0,
        },
      ],
    )
    equal(
      run.log(
        200.0,
        Input.cast(abilityId, boss, Some({id: "10FF0002", name: "Other"}), None),
      ).alerts,
      [],
    )
  })
)

check("r9n", "counts each bat once and does not rearm a ring after its warning", () => {
  let run = driver()
  let first = "273 111:40000010:0197:11D1:0:0:0"
  run.log(100.0, "271 10F:40000010:0:00:00:106:100:0")->ignore
  run.log(100.0, first)->ignore
  run.log(200.0, first)->ignore
  run.log(300.0, "271 10F:40000011:3.14159265:00:00:94:100:0")->ignore
  run.log(300.0, "273 111:40000011:0197:11D1:0:0:0")->ignore
  partial(
    run.tick(4200.0).alerts,
    [{"messageKey": "batInner", "values": {"first": "S", "second": "N"}}],
  )
  run.log(4400.0, first)->ignore
  equal(run.tick(8500.0).alerts, [])
  partial(run.tick(9800.0).alerts, [{"messageKey": "avoidBats"}])
  partial(run.tick(13300.0).alerts, [{"messageKey": "middle"}])
  equal(run.tick(20000.0).alerts, [])
  run.log(20100.0, "273 111:40000012:0197:11D1:0:0:0")->ignore
  partial(run.tick(24200.0).alerts, [{"messageKey": "avoidBats"}])
})
