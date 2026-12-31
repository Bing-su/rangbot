open EncounterTimelineScenario
type escElonCase = {strategy: string, job: float, start: string, en: string, ko: string}
let registration = registration("dt-trial-zelenia-ex")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Zelenia"}
let shade: Input.actor = {id: "40000002", name: "Zelenia's Shade"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Ally"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~language="en", ~strategy="none", ~job=JobIds.jobIds.pld->Int.toFloat, ()) => {
  let run = createDriver(
    entry,
    "zelenia-ex",
    Some(language),
    Some(dict{"dt-trial-zelenia-ex.escelonsFall": strategy}),
  )
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4F7")))->ignore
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
let marker = (id, ~target=player, ()) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
let observeDps = (run: Driver.driver) => {
  run.log(
    100.0,
    `AddCombatant 03:${Driver.text(other.id)}:${Driver.text(
        other.name,
      )}:16:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0`,
  )->ignore
}
let tile = (location, flag) => {
  `257 101:800375A9:${flag}:${location}:F3:0000`
}
[("A8CD", "/middle-1669", 11000.0), ("AA16", "/queen-s-crusade-3521", 1000.0)]->Array.forEach(((
  ability,
  suffix,
  remainingMs,
)) =>
  check("zelenia-ex", `recovers at ${ability} and resets on wipe`, () => {
    let run = driver(~language="ko", ())
    let source: Input.actor = {...boss, name: "젤레니아"}
    equal(running(run.log(100.0, Input.action("A89E", source, None))), Some(false))
    let aoe = Input.action(ability, source, None)->String.replaceRegExp(/^21\|/, "22|")
    equal(
      timelineFrame(run.log(1000.0, aoe))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/main"),
    )
    equal(remaining(run, suffix), Some(remainingMs))
    run.log(2000.0, wipe)->ignore
    equal(run.upcoming(), [])
  })
)

(
  [
    {
      strategy: "none",
      job: JobIds.jobIds.pld->Int.toFloat,
      start: "near",
      en: "Near bait first",
      ko: "가까이 유도 먼저",
    },
    {
      strategy: "dpsIn",
      job: JobIds.jobIds.pld->Int.toFloat,
      start: "out",
      en: "Start out",
      ko: "바깥 시작",
    },
    {
      strategy: "supportFirst",
      job: JobIds.jobIds.whm->Int.toFloat,
      start: "in",
      en: "Start in",
      ko: "안 시작",
    },
    {
      strategy: "dpsFirst",
      job: JobIds.jobIds.drg->Int.toFloat,
      start: "in",
      en: "Start in",
      ko: "안 시작",
    },
  ]: array<escElonCase>
)->Array.forEach(({strategy, job, start, en, ko}) =>
  checkAsync(
    "zelenia-ex",
    `applies the ${Driver.text(strategy)} strategy to the first pair of Escelon bait signals`,
    async () => {
      let run = driver(~language="en", ~strategy, ~job, ())
      equal(run.log(100.0, Input.gain("B9A", boss, boss, Some("2F6"), None)).alerts, [])
      let alert = at(run.log(150.0, Input.gain("B9A", boss, boss, Some("2F6"), None)).alerts, 0)
      partial(
        alert,
        {
          "messageKey": "swapAfterFirstAndThird",
          "dueMs": 150.0,
          "durationMs": 19000.0,
          "values": {"start": start},
        },
      )
      let (english, korean) = await Promise.all2((
        ContentRuntime.createI18n("en", entry.catalogs),
        ContentRuntime.createI18n("ko", entry.catalogs),
      ))
      let values: ContentRuntime.messageOptions = {values: ?renderValues(alert)}
      equal(
        translatedMessage(english, "swapAfterFirstAndThird", Some(values)),
        Some(Driver.text(en) ++ ", Swap after first+third"),
      )
      equal(
        translatedMessage(korean, "swapAfterFirstAndThird", Some(values)),
        Some(Driver.text(ko) ++ ", 1번째와 3번째 후 교대"),
      )
    },
  )
)

check(
  "zelenia-ex",
  "clears Escelon evidence after 30 seconds and uses swap-after-second for different baits",
  () => {
    let run = driver()
    let near = Input.gain("B9A", boss, boss, Some("2F6"), None)
    let far = Input.gain("B9A", boss, boss, Some("2F7"), None)
    run.log(100.0, near)->ignore
    partial(
      run.log(150.0, far).alerts,
      [{"messageKey": "swapAfterSecond", "values": {"start": "near"}}],
    )
    equal(run.log(30100.0, far).alerts, [])
    partial(
      run.log(30200.0, near).alerts,
      [{"messageKey": "swapAfterSecond", "values": {"start": "far"}}],
    )
  },
)

[
  ("00020001", "A9BA", "bloom2OutWest"),
  ("00020001", "A9BB", "bloom2InEast"),
  ("01000040", "A9BA", "bloom2OutEast"),
  ("00800040", "A9BB", "bloom2InWest"),
]->Array.forEach(((flag, id, key)) =>
  check("zelenia-ex", `resolves the second Bloom's ${flag} tile and ${id} safe-ring order`, () => {
    let run = driver()
    run.log(100.0, Input.cast("AA14", boss, None, None))->ignore
    equal(run.log(200.0, Input.cast(id, boss, None, None)).alerts, [])
    run.log(300.0, tile("0A", flag))->ignore
    partial(
      run.log(400.0, Input.cast(id, boss, None, None)).alerts,
      [{"messageKey": key, "dueMs": 400.0, "durationMs": 11400.0}],
    )
    equal(run.log(500.0, Input.cast(id, boss, None, None)).alerts, [])
  })
)

check("zelenia-ex", "assigns Bloom 3 towers after learning a marked player's role", () => {
  let run = driver()
  run.log(10.0, Input.cast("AA15", boss, None, None))->ignore
  equal(run.log(50.0, marker("0250", ~target=other, ())).alerts, [])
  observeDps(run)->ignore
  partial(
    run.log(200.0, marker("0250", ~target=other, ())).alerts,
    [{"messageKey": "soakTower", "dueMs": 200.0}],
  )
})

checkAsync(
  "zelenia-ex",
  "resolves the fourth Bloom's rose and spread halves after collecting tiles for 500 ms",
  async () => {
    let run = driver(~language="ko", ())
    observeDps(run)->ignore
    run.log(1000.0, Input.cast("AA16", boss, None, None))->ignore
    run.log(2000.0, tile("0F", "00020001"))->ignore
    run.log(2200.0, tile("10", "01000040"))->ignore
    equal(run.tick(2499.0).alerts, [])
    partial(run.tick(2500.0).alerts, [{"messageKey": "rosesNorth", "dueMs": 2500.0}])
    let alert = at(run.log(3000.0, marker("0250", ~target=other, ())).alerts, 0)
    partial(
      alert,
      {"messageKey": "bloom4PersonalSpread", "dueMs": 3000.0, "values": {"half": "south"}},
    )
    let i18n = await ContentRuntime.createI18n("ko", entry.catalogs)
    equal(
      translatedMessage(i18n, "bloom4PersonalSpread", Some({values: ?renderValues(alert)})),
      Some("산개징 대상자, 남쪽에서 산개"),
    )
  },
)

[("tile first", true), ("chakram first", false)]->Array.forEach(((_label, tileFirst)) =>
  check(
    "zelenia-ex",
    `uses both the tile and chakram heading in the fifth Bloom (${_label})`,
    () => {
      let run = driver()
      run.log(100.0, Input.cast("AA17", boss, None, None))->ignore
      let board = tile("0C", "00020001")
      let chakram = "271 10F:40000010:0:00:00:90:90:0"
      run.log(200.0, tileFirst ? board : chakram)->ignore
      run.log(300.0, tileFirst ? chakram : board)->ignore
      partial(
        run.session.alerts,
        [{"messageKey": "bloom5Start", "dueMs": 300.0, "values": {"direction": "NE"}}],
      )
      run.log(350.0, "271 10F:40000011:0:00:00:110:110:0")->ignore
      partial(
        run.log(400.0, Input.cast("A9BB", boss, None, None)).alerts,
        [
          {
            "messageKey": "bloom5InFirst",
            "dueMs": 400.0,
            "durationMs": 11400.0,
            "values": {"first": "NE", "second": "SW"},
          },
        ],
      )
    },
  )
)

type hazardCase = {target: Input.actor, id: string, key: string, role: string}
(
  [
    {target: player, id: "A8E1", key: "bloom6RoseIn", role: "roseOnYou"},
    {target: player, id: "A8DF", key: "bloom6RoseOut", role: "roseOnYou"},
    {target: other, id: "A8DF", key: "bloom6Tower", role: "towerLater"},
  ]: array<hazardCase>
)->Array.forEach(({target, id, key, role}) =>
  check("zelenia-ex", `announces ${Driver.text(key)} for Holy Hazard during Bloom 6`, () => {
    let run = driver()
    observeDps(run)->ignore
    run.log(200.0, Input.cast("AA17", boss, None, None))->ignore
    equal(run.log(400.0, Input.cast(id, boss, None, None)).alerts, [])
    run.log(6000.0, Input.cast("AA18", boss, None, None))->ignore
    partial(run.log(6100.0, marker("0250", ~target, ())).alerts, [{"messageKey": role}])
    run.log(6200.0, tile("0D", "01000040"))->ignore
    partial(
      run.log(6300.0, Input.cast(id, boss, None, None)).alerts,
      [{"messageKey": key, "dueMs": 6300.0, "durationMs": 11400.0}],
    )
  })
)

check(
  "zelenia-ex",
  "keeps only the cleave instruction at Bloom 6 when the role marker was missed",
  () => {
    let run = driver()
    run.log(100.0, Input.action("AA18", boss, None))->ignore
    partial(
      run.log(200.0, Input.cast("A8DF", boss, None, None)).alerts,
      [{"messageKey": "bloom6Dodge", "dueMs": 200.0}],
    )
  },
)

check(
  "zelenia-ex",
  "keeps Shock's personal 7-second movement reminder and clears it on wipe",
  () => {
    let run = driver()
    equal(run.log(100.0, marker("0245", ~target=other, ())).alerts, [])
    partial(run.log(200.0, marker("0245", ())).alerts, [{"messageKey": "global.spread"}])
    equal(run.tick(7199.0).alerts, [])
    partial(run.tick(7200.0).alerts, [{"messageKey": "global.move", "dueMs": 7200.0}])
    run.log(8000.0, marker("0245", ()))->ignore
    run.log(9000.0, wipe)->ignore
    equal(run.tick(16000.0).alerts, [])
  },
)

[(0.0, "east"), (Math.Constants.pi, "west")]->Array.forEach(((heading, key)) =>
  check("zelenia-ex", `applies Power Break's source heading ${Driver.text(heading)}`, () => {
    let line = Input.cast("A8B0", shade, None, None)->String.split(":")
    line->Array.setUnsafe(line->Array.length - 1, Driver.text(heading))
    partial(
      driver().log(100.0, line->Array.join(":")).alerts,
      [{"messageKey": key, "dueMs": 100.0}],
    )
  })
)

check("zelenia-ex", "keeps the sixth Bloom assignment through its own resolution", () => {
  let run = driver()
  observeDps(run)->ignore
  run.log(100.0, Input.cast("AA18", boss, None, None))->ignore
  partial(run.log(300.0, marker("0250", ~target=other, ())).alerts, [{"messageKey": "towerLater"}])
  run.log(5500.0, Input.action("AA18", boss, None))->ignore
  run.log(11000.0, Input.action("AA17", shade, None))->ignore
  partial(
    run.log(11100.0, Input.cast("A8DF", boss, None, None)).alerts,
    [{"messageKey": "bloom6Tower"}],
  )
})

check("zelenia-ex", "ignores a shade cast before recovering the boss's sixth Bloom", () => {
  let run = driver()
  run.log(100.0, Input.cast("AA17", shade, None, None))->ignore
  run.log(200.0, Input.action("AA18", boss, None))->ignore
  partial(
    run.log(300.0, Input.cast("A8DF", boss, None, None)).alerts,
    [{"messageKey": "bloom6Dodge"}],
  )
})

check(
  "zelenia-ex",
  "an incomplete Escelon pair expires and the second signal never extends the deadline",
  () => {
    let run = driver()
    let near = Input.gain("B9A", boss, boss, Some("2F6"), None)
    let far = Input.gain("B9A", boss, boss, Some("2F7"), None)
    equal(run.log(100.0, near).alerts, [])
    equal(run.log(30100.0, far).alerts, [])
    partial(
      run.log(60099.0, far).alerts,
      [{"messageKey": "swapAfterFirstAndThird", "values": {"start": "far"}}],
    )
    equal(run.log(60100.0, near).alerts, [])
    partial(
      run.log(60200.0, far).alerts,
      [{"messageKey": "swapAfterSecond", "values": {"start": "near"}}],
    )
  },
)
