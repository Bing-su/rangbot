open EncounterTimelineScenario
type fangCase = {
  mirrored: bool,
  language: string,
  name: string,
  coords: array<array<string>>,
  text: string,
}
let registration = registration("dt-trial-zoraal-ja")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Zoraal Ja"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let third: Input.actor = {id: "10000003", name: "Third"}
let checkpoint = "266 10A:40000001:2493:44BF"
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~language="en", ()) => {
  let run = createDriver(entry, "zoraal-ja", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4B0")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": JobIds.jobIds.pld->Int.toFloat,
    }),
  )->ignore
  run
}
let fang = (id, ability, x, y, ~name="Fang", ()) => {
  `StartsCasting 14:${id}:${Driver.text(name)}:${ability}:Sword:E0000000::1.50:${x}:${y}:0:0`
}
check(
  "zoraal-ja",
  "moves from P1 to the intermission on Soul Overflow and from the yell to P2",
  () => {
    let run = driver()
    equal(running(run.log(100.0, "260 104:0:1:0:1")), Some(false))
    run.log(200.0, "260 104:0:0:1:0")->ignore
    equal(
      timelineFrame(run.log(300.0, "260 104:0:1:0:1"))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("fight/duel"),
    )
    let midpoint = run.log(168000.0, Input.cast("9370", boss, None, None))
    partial(
      midpoint.alerts,
      [{"messageKey": "global.bigAoe", "severity": "alert", "dueMs": 168000.0}],
    )
    equal(
      timelineFrame(midpoint)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/intermission"),
    )
    equal(remaining(run, "/soul-overflow-3000"), Some(7000.0))
    equal(
      timelineFrame(run.log(255000.0, checkpoint))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("fight/platforms"),
    )
    equal(remaining(run, "/smiting-circuit-4071"), Some(15800.0))
  },
)

check(
  "zoraal-ja",
  "uses the checkpoint yell after a wipe and ignores unrelated or duplicate yells",
  () => {
    let run = driver()
    equal(running(run.log(100.0, "266 10A:40000001:2494:44BF")), Some(false))
    equal(
      timelineFrame(run.log(1000.0, checkpoint))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("fight/platforms"),
    )
    equal(
      timelineFrame(run.log(2000.0, checkpoint))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("fight/platforms"),
    )
    equal(remaining(run, "/smiting-circuit-4071"), Some(14800.0))
    run.log(2500.0, wipe)->ignore
    equal(run.upcoming(), [])
    equal(
      timelineFrame(run.log(4000.0, checkpoint))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("fight/platforms"),
    )
    equal(remaining(run, "/smiting-circuit-4071"), Some(15800.0))
  },
)

check("zoraal-ja", "recovers the intermission from the hit without inventing the opener", () => {
  let run = driver(~language="ko", ())
  let result = run.log(1000.0, Input.action("9370", {...boss, name: "조라쟈"}, None))
  let frame = timelineFrame(result)->Option.getOrThrow(~message="Missing Zoraal Ja timeline")

  equal(frame.TimelineState.phaseId, Some("fight/intermission"))
  let rows = TimelineRuntime.project(frame, {horizonMs: 100000.0, maxRows: 10.0}).rows
  equal(
    rows
    ->Array.find(({eventId}) => eventId->String.endsWith("/targetable-3818"))
    ->Option.map(row => row.remainingMs),
    Some(81800.0),
  )
})

[398400.0, 399400.0, 399500.0]->Array.forEach(at =>
  check("zoraal-ja", `aligns reprise to Dawn Of An Age at ${Driver.text(at)} ms`, () => {
    let run = driver()
    run.log(1000.0, checkpoint)->ignore
    run.log(212000.0, Input.action("9354", boss, None))->ignore
    let result = run.log(at, Input.action("9354", boss, None))
    equal(
      timelineFrame(result)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/platforms"),
    )
    equal(timelineFrame(result)->Option.flatMap(frame => frame.TimelineState.timelineError), None)
    equal(remaining(run, "/gateway-6164"), Some(14100.0))
  })
)

[(Math.Constants.pi, "backThenFront"), (0.0, "frontThenBack")]->Array.forEach(((heading, key)) =>
  check(
    "zoraal-ja",
    `uses the first sword's heading ${Driver.text(heading)}, suppressing the second cast`,
    () => {
      let run = driver()
      partial(
        run.log(100.0, `263 107:40000002:9352:100:100:0:${Driver.text(heading)}`).alerts,
        [{"messageKey": key, "severity": "alert", "dueMs": 100.0, "durationMs": 7300.0}],
      )
      equal(run.log(200.0, "263 107:40000003:9352:100:100:0:0").alerts, [])
    },
  )
)

check(
  "zoraal-ja",
  "keeps the Vorpal Trail warning offsets and cancels the second after a wipe",
  () => {
    let run = driver()
    let cast = Input.cast("934E", boss, None, None)
    partial(
      run.log(100.0, cast).alerts,
      [{"messageKey": "contracting", "dueMs": 100.0, "durationMs": 9500.0}],
    )
    equal(run.tick(11599.0).alerts, [])
    partial(
      run.tick(11600.0).alerts,
      [{"messageKey": "expanding", "dueMs": 11600.0, "durationMs": 9500.0}],
    )
    run.log(13000.0, cast)->ignore
    run.log(15000.0, wipe)->ignore
    equal(run.tick(25000.0).alerts, [])
  },
)

check(
  "zoraal-ja",
  "preserves the Bitter Reaping target pair and clears it before the next use",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("937A", boss, Some(other), None))->ignore
    run.log(140.0, Input.cast("937A", boss, Some(other), None))->ignore
    run.log(150.0, Input.cast("937A", boss, Some(third), None))->ignore
    equal(run.tick(299.0).alerts, [])
    partial(
      run.tick(300.0).alerts,
      [
        {
          "messageKey": "global.tankBusterOnPlayer",
          "dueMs": 300.0,
          "severity": "info",
          "values": {"player": "Other + Third"},
        },
      ],
    )
    run.log(1500.0, Input.cast("937A", boss, Some(player), None))->ignore
    partial(
      run.tick(1700.0).alerts,
      [{"messageKey": "global.tankBusterOnYou", "dueMs": 1700.0, "severity": "info"}],
    )
  },
)

(
  [
    {
      mirrored: false,
      language: "en",
      name: "Fang",
      coords: [["100", "89"], ["111", "100"], ["100", "111"]],
      text: "West",
    },
    {
      mirrored: true,
      language: "ko",
      name: "쌍송곳니",
      coords: [["78.79", "67.79"], ["89.79", "121.21"], ["121.21", "132.21"]],
      text: "서쪽",
    },
  ]: array<fangCase>
)->Array.forEach(({mirrored, language, name, coords, text}) =>
  checkAsync(
    "zoraal-ja",
    `finds the one safe Chasm corner with mirrored=${Driver.text(mirrored)} in ${Driver.text(
        language,
      )}`,
    async () => {
      let run = driver(~language, ())
      if mirrored {
        run.log(100.0, Input.cast("9359", {...boss, name: "조라쟈"}, None, None))->ignore
      }
      coords->Array.forEachWithIndex(
        (point, ordinal) => {
          let index = Int.toFloat(ordinal)
          let x = point->Array.get(0)->Option.getOr("")
          let y = point->Array.get(1)->Option.getOr("")
          run.log(
            200.0 +. index *. 50.0,
            fang("4000001" ++ Driver.text(index), "9358", x, y, ~name, ()),
          )->ignore
        },
      )
      equal(run.tick(399.0).alerts, [])
      let alert = at(run.tick(400.0).alerts, 0)
      partial(alert, {"messageKey": "west", "speechKey": "west", "dueMs": 400.0})
      let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(translated(i18n, "west", None), Some(text))
    },
  )
)

check("zoraal-ja", "two track windows can overlap without replacing either deadline", () => {
  let run = driver()
  run.log(100.0, fang("40000010", "9361", "", "66.02", ()))->ignore
  run.log(1100.0, fang("40000011", "9361", "", "66.02", ()))->ignore
  partial(run.tick(2100.0).alerts, [{"messageKey": "avoidLineCleaves", "dueMs": 2100.0}])
  equal(run.tick(3099.0).alerts, [])
  partial(run.tick(3100.0).alerts, [{"messageKey": "avoidLineCleaves", "dueMs": 3100.0}])
  equal(run.failures, [])
})

check(
  "zoraal-ja",
  "keeps the line-cleave fallback for incomplete coordinates and resolves a later two-platform wave",
  () => {
    let run = driver()
    run.log(100.0, fang("40000010", "9361", "", "66.02", ()))->ignore
    partial(
      run.tick(2100.0).alerts,
      [{"messageKey": "avoidLineCleaves", "dueMs": 2100.0, "durationMs": 10500.0}],
    )
    run.log(4000.0, fang("40000011", "9361", "77.02", "66.02", ()))->ignore
    run.log(4100.0, fang("40000012", "9361", "122.98", "66.02", ()))->ignore
    equal(run.tick(5999.0).alerts, [])
    partial(
      run.tick(6000.0).alerts,
      [{"messageKey": "insideEast", "dueMs": 6000.0, "durationMs": 10500.0}],
    )
  },
)

checkAsync(
  "zoraal-ja",
  "lets the side arrive during Half Circuit's delay and consumes it on delivery",
  async () => {
    let run = driver(~language="ko", ())
    run.log(100.0, Input.cast("936E", boss, None, None))->ignore
    run.log(200.0, Input.cast("936B", boss, None, None))->ignore
    equal(run.tick(399.0).alerts, [])
    partial(run.tick(400.0).alerts, [{"messageKey": "underLeft", "dueMs": 400.0}])
    run.log(500.0, Input.cast("936F", boss, None, None))->ignore
    partial(run.tick(800.0).alerts, [{"messageKey": "global.getOut", "dueMs": 800.0}])
    let i18n = await ContentRuntime.createI18n("ko", entry.catalogs)
    equal(translated(i18n, "underLeft", None), Some("대상 아래로 + 보스 왼쪽"))
  },
)

check("zoraal-ja", "late Bitter Reaping targets do not join the next pair", () => {
  let run = driver()
  let reaping = target => Input.cast("937A", boss, Some(target), None)
  run.log(100.0, reaping(other))->ignore
  run.tick(300.0)->ignore
  run.log(310.0, reaping(player))->ignore
  run.log(2000.0, reaping(third))->ignore
  partial(
    run.tick(2200.0).alerts,
    [{"messageKey": "global.tankBusterOnPlayer", "values": {"player": "Third"}}],
  )
})

check("zoraal-ja", "dutys-edge names only the primary target even when it arrives last", () => {
  let run = driver()
  let (primary, secondary) = Input.twoTargetRows("8AEF", boss, "1010")
  equal(run.log(1000.0, secondary).alerts, [])
  partial(run.log(1100.0, primary).alerts, [{"messageKey": "global.stackOnPlayer"}])
})

check("zoraal-ja", "overlapping circuits each spend the latest unclaimed side at delivery", () => {
  let run = driver()
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  cast(100.0, "936E")
  cast(150.0, "936F")
  cast(200.0, "936E")
  cast(399.0, "936C")
  partial(run.tick(400.0).alerts, [{"messageKey": "underRight"}])
  partial(run.tick(450.0).alerts, [{"messageKey": "global.getOut"}])
  cast(499.0, "936B")
  partial(run.tick(500.0).alerts, [{"messageKey": "underLeft"}])
})

check("zoraal-ja", "Bitter Reaping opens even when its first target is not a player", () => {
  let run = driver()
  run.log(100.0, Input.cast("937A", boss, Some(boss), None))->ignore
  run.log(299.0, Input.cast("937A", boss, Some(other), None))->ignore
  partial(
    run.tick(300.0).alerts,
    [{"messageKey": "global.tankBusterOnPlayer", "dueMs": 300.0, "values": {"player": "Other"}}],
  )
  equal(run.failures, [])
})
