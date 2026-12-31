open EncounterTimelineScenario
let entry = registration("dt-raid-r8s")
let registration = entry
let player: Input.actor = {id: "10FF0001", name: "Player"}
let other: Input.actor = {id: "10FF0002", name: "Player"}
let point = (id, x, y) => `271 10F:${id}:0:00:00:${Driver.text(x)}:${Driver.text(y)}:0`
let tether = id => `Tether 23:40000001:Howling Blade:${id}:Player:0000:0000:0054:0000:0000:0000`
let driver = (~language="en", ~start=true, ()) => {
  let run = createDriver(registration, "r8s-twofold", Some(language), None)
  let boss: Input.actor = {
    id: "40000001",
    name: language == "en" ? "Howling Blade" : "하울링 블레이드",
  }
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EF"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 24.0,
    }),
  )->ignore
  if start {
    run.log(100.0, Input.cast("A471", boss, None, None))->ignore
  }
  (run, boss)
}
[
  ("en", 115.0, "SE", "Pass Tether to SE", ["NE", "NW", "SW"]),
  ("ko", 115.0, "SE", "선 넘기기: 남동", ["NE", "NW", "SW"]),
  ("en", 85.0, "SW", "Pass Tether to SW", ["NW", "NE", "SE"]),
  ("ko", 85.0, "SW", "선 넘기기: 남서", ["NW", "NE", "SE"]),
]->Array.forEach(((language, x, start, text, steps)) =>
  checkAsync(
    "r8s-twofold",
    `preserves the ${language} route starting on the ${Driver.text(x)} side`,
    async () => {
      let (run, boss) = driver(~language, ())
      run.log(200.0, point(player.id, x, 85.0))->ignore
      partial(
        run.log(300.0, tether(player.id)).alerts,
        [
          {
            "messageKey": "passTether",
            "dueMs": 300.0,
            "severity": "info",
            "values": {"dir": start},
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          "passTether",
          Some({language, values: dict{"dir": ContentRuntime.Text(start)}}),
        ),
        Some(text),
      )
      steps->Array.forEachWithIndex(
        (dir, ordinal) => {
          let index = Int.toFloat(ordinal)
          let atMs = 1000.0 +. index *. 2000.0
          run.log(atMs, point(player.id, x, 85.0))->ignore
          partial(
            run.log(atMs +. 100.0, Input.action("A472", boss, None)).alerts,
            [
              {
                "messageKey": "passTether",
                "dueMs": atMs +. 100.0,
                "durationMs": 3000.0,
                "values": {"dir": dir},
              },
            ],
          )
        },
      )
      equal(run.log(7100.0, Input.action("A472", boss, None)).alerts, [])
      equal(run.frames->Array.flatMap(frame => frame.positionRequests), [])
    },
  )
)

[true, false]->Array.forEach(you =>
  check(
    "r8s-twofold",
    `keeps the pass-time owner when tether identity changes during acquisition: ${Driver.text(
        you,
      )}`,
    () => {
      let (run, boss) = driver()
      let target = you ? player : other
      run.log(200.0, point(target.id, 125.0, 110.0))->ignore
      run.log(300.0, tether(target.id))->ignore
      run.log(2000.0, Input.action("A472", boss, None))->ignore
      let request = run.request(None)
      run.log(2050.0, tether(you ? other.id : player.id))->ignore
      partial(
        run.reply(
          2100.0,
          request,
          PositionQuery.Positions({
            positions: [{actorId: player.id, sampledAtMs: 2090.0, x: 75.0, y: 110.0}],
          }),
        ).alerts,
        [{"messageKey": you ? "passTether" : "baitNear", "dueMs": 2100.0, "values": {"dir": "NE"}}],
      )
    },
  )
)

check(
  "r8s-twofold",
  "withholds a directional pass without the initial side, then clears it on wipe",
  () => {
    let (run, boss) = driver()
    run.log(200.0, point(player.id, 75.0, 110.0))->ignore
    let frame = run.log(300.0, Input.action("A472", boss, None))
    equal(frame.alerts, [])
    equal(frame.ruleTrace->Array.some(({reason}) => reason == "insufficientEvidence"), true)
    run.log(400.0, "Director 21:80034E6C:4000000F:4EF:00:00:00")->ignore
    run.log(500.0, Input.cast("A471", boss, None, None))->ignore
    partial(
      run.session.sharedState,
      {"twofold": {"side": Null.null, "wave": 0.0, "you": Null.null}},
    )
    run.log(600.0, point(other.id, 75.0, 110.0))->ignore
    partial(
      run.log(700.0, tether(other.id)).alerts,
      [{"messageKey": "tetherDirection", "values": {"dir": "SW"}}],
    )
  },
)

check(
  "r8s-twofold",
  "ignores a tether before Twofold without consuming the opening warning",
  () => {
    let (run, boss) = driver(~start=false, ())
    run.log(50.0, tether(other.id))->ignore
    run.log(100.0, Input.cast("A471", boss, None, None))->ignore
    run.log(200.0, point(player.id, 115.0, 85.0))->ignore
    partial(
      run.log(300.0, tether(player.id)).alerts,
      [{"messageKey": "passTether", "values": {"dir": "SE"}}],
    )
  },
)

check(
  "r8s-twofold",
  "does not carry a pass direction into a later Twofold without a tether",
  () => {
    let (run, boss) = driver()
    run.log(200.0, point(player.id, 115.0, 85.0))->ignore
    run.log(300.0, tether(player.id))->ignore
    run.log(2000.0, Input.cast("A477", boss, None, None))->ignore
    run.log(60000.0, Input.cast("A471", boss, None, None))->ignore
    run.log(60100.0, point(player.id, 115.0, 85.0))->ignore
    let frame = run.log(60200.0, Input.action("A472", boss, None))
    equal(frame.alerts, [])
    equal(frame.ruleTrace->Array.some(({reason}) => reason == "insufficientEvidence"), true)
  },
)

check(
  "r8s-twofold",
  "accepts the first tether again on restart before the old 50-second cooldown",
  () => {
    let (run, boss) = driver()
    run.log(200.0, point(player.id, 115.0, 85.0))->ignore
    run.log(300.0, tether(player.id))->ignore
    equal(run.log(400.0, tether(other.id)).alerts, [])
    run.log(2000.0, Input.cast("A471", boss, None, None))->ignore
    run.log(2100.0, point(player.id, 75.0, 85.0))->ignore
    partial(
      run.log(2200.0, tether(player.id)).alerts,
      [{"messageKey": "passTether", "values": {"dir": "SW"}}],
    )
  },
)

check("r8s-twofold", "a position reply from an earlier Twofold cannot set the new side", () => {
  let (run, boss) = driver()
  run.log(1900.0, tether(player.id))->ignore
  let request = run.request(None)
  run.log(2000.0, Input.cast("A471", boss, None, None))->ignore
  let reply = run.reply(
    2050.0,
    request,
    PositionQuery.Positions({
      positions: [{actorId: player.id, sampledAtMs: 2040.0, x: 115.0, y: 85.0}],
    }),
  )
  equal(reply.alerts, [])
  partial(run.session.sharedState, {"twofold": {"side": Null.null, "you": Null.null}})
})

check("r8s-twofold", "a delayed target row cannot advance the pass wave twice", () => {
  let (run, boss) = driver()
  let (first, late) = Input.twoTargetRows("A472", boss, "1234")
  run.log(200.0, point(player.id, 75.0, 110.0))->ignore
  run.log(300.0, first)->ignore
  partial(run.session.sharedState, {"twofold": {"wave": 1}})
  run.log(1900.0, point(player.id, 75.0, 110.0))->ignore
  run.log(2000.0, late)->ignore
  partial(run.session.sharedState, {"twofold": {"wave": 1}})
})

check(
  "r8s-twofold",
  "clears the tether and wave on phase two while retaining the platform count",
  () => {
    let (run, boss) = driver(~start=false, ())
    run.log(100.0, Input.cast("AA0A", boss, None, None))->ignore
    run.log(200.0, Input.cast("A471", boss, None, None))->ignore
    run.log(300.0, point(player.id, 115.0, 85.0))->ignore
    run.log(400.0, tether(player.id))->ignore
    run.log(500.0, Input.action("A472", boss, None))->ignore
    partial(run.session.sharedState, {"twofold": {"wave": 1}, "platforms": 4})
    run.log(2000.0, Input.action("A82D", boss, Some({actionSequence: "12"})))->ignore
    partial(
      run.session.sharedState,
      {"twofold": {"wave": 0, "side": Null.null, "you": Null.null}, "platforms": 4},
    )
  },
)
