open EndwalkerDungeonScenario
type openingSignal = {packet: string, line: string, eventId: string, delay: float}
@module("$project/tests/fixtures/cactbot/aetherfont.txt?raw")
external sourceTimeline: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/the-aetherfont/timeline.kdl?raw")
external timeline: string = "default"
let entry = registration("ew-dungeon-the-aetherfont")
let registration = entry
type rotation = {
  boss: string,
  arena: string,
  actor: string,
  anchor: string,
  origin: float,
  first: float,
  repeat: float,
  end: float,
  earlier?: float,
  nextId: string,
  tailId: string,
  delay: float,
}
let rotations: array<rotation> = [
  {
    boss: "lyngbakr",
    arena: "10CD",
    actor: "Lyngbakr",
    anchor: "8237",
    origin: 100000.0,
    first: 154800.0,
    repeat: 264500.0,
    end: 500000.0,
    earlier: 131800.0,
    nextId: "upsweep-1635",
    tailId: "upsweep-2732",
    delay: 8700.0,
  },
  {
    boss: "arkas",
    arena: "10CE",
    actor: "Arkas",
    anchor: "8254",
    origin: 500000.0,
    first: 572300.0,
    repeat: 665000.0,
    end: 1000000.0,
    nextId: "lightning-rampage-1-5834",
    tailId: "lightning-rampage-1-6761",
    delay: 11100.0,
  },
  {
    boss: "octomammoth",
    arena: "10CF",
    actor: "Mammoth Tentacle",
    anchor: "8244",
    origin: 1000000.0,
    first: 1208300.0,
    repeat: 1266600.0,
    end: Float.Constants.positiveInfinity,
    earlier: 1130800.0,
    nextId: "saline-spit-12136",
    tailId: "saline-spit-12719",
    delay: 5300.0,
  },
]
let document = readDocument(timeline)
let fresh = createTimeline(document)
let upcoming = frame => TimelineRuntime.project(frame, {horizonMs: 20000.0, maxRows: 25.0}).rows
let seal = param1 => dict{"id": "7DC", "param1": param1}
rotations->Array.forEach(scenario =>
  check("the-aetherfont", `preserves ${scenario.boss}'s source rows and clock corrections`, () => {
    let {boss, origin, first, repeat, end, anchor} = scenario
    let parsed = TimelineSourceParity.parse({path: "aetherfont.txt", source: sourceTimeline})
    equal(parsed.diagnostics, [])
    let rows = parsed.rows->Array.filter(row => row.kind == "event")
    let opening = document.phases->Array.find(({id}) => id == `${boss}/opening`)
    let rotation = document.phases->Array.find(({id}) => id == `${boss}/rotation`)
    if opening == None || rotation == None {
      JsError.throwWithMessage("Missing rotation for " ++ boss)
    }
    scheduleMatches(
      rows->Array.filter(({atMs}) => atMs > origin && atMs < first),
      opening,
      origin,
    )->ignore
    let repeatRows = rows->Array.filter(({atMs}) => atMs >= first && atMs < end)
    let repeatRows = repeatRows->Array.map(
      row =>
        ((row.atMs == first && boss != "octomammoth") || row.atMs == repeat) &&
          row.signal
          ->Option.flatMap(signal => signal.fields->Dict.get("id"))
          ->Option.mapOr(false, values => values->Array.includes(anchor))
          ? {...row, signal: None}
          : row,
    )
    scheduleMatches(repeatRows, rotation, first)->ignore
  })
)

rotations->Array.forEach(scenario =>
  check("the-aetherfont", `replays ${scenario.boss}'s initial transition window`, () => {
    let {boss, arena, actor, anchor, origin, first, ?earlier, nextId, delay} = scenario
    let effect = dict{"id": anchor, "source": actor}
    let opening = TimelineReplay.advance(fresh, 0.0, Some("SystemLogMessage"), Some(seal(arena)))
    let firstAt = first -. origin
    equal(
      TimelineReplay.advance(fresh, firstAt, Some("Ability"), Some(effect)).TimelineState.running,
      false,
    )
    [earlier->Option.getOr(origin +. 1000.0) -. origin, firstAt -. 2501.0]->Array.forEach(
      at => {
        equal(
          TimelineReplay.advance(opening, at, Some("Ability"), Some(effect)).TimelineState.phaseId,
          Some(`${boss}/opening`),
        )
      },
    )
    let projectedNext = {"eventId": `${boss}/rotation/${nextId}`, "remainingMs": delay}
    contains(
      upcoming(TimelineReplay.advance(opening, firstAt -. 2500.0, Some("Ability"), Some(effect))),
      someObject(projectedNext),
    )
    equal(
      TimelineReplay.advance(opening, firstAt -. 1.0, None, None).TimelineState.phaseId,
      Some(`${boss}/opening`),
    )
    let rotation = TimelineReplay.advance(opening, firstAt, None, None)
    equal(rotation.TimelineState.phaseId, Some(`${boss}/rotation`))
    contains(
      upcoming(TimelineReplay.advance(rotation, firstAt +. 2499.0, Some("Ability"), Some(effect))),
      someObject(projectedNext),
    )
    equal(
      upcoming(TimelineReplay.advance(rotation, firstAt +. 2500.0, Some("Ability"), Some(effect))),
      upcoming(TimelineReplay.advance(rotation, firstAt +. 2500.0, None, None)),
    )
  })
)

rotations->Array.forEach(scenario =>
  check("the-aetherfont", `replays ${scenario.boss}'s repeating effect window`, () => {
    let {boss, arena, actor, anchor, origin, first, repeat, nextId, tailId, delay} = scenario
    let effect = dict{"id": anchor, "source": actor}
    let opening = TimelineReplay.advance(fresh, 0.0, Some("SystemLogMessage"), Some(seal(arena)))
    let rotation = TimelineReplay.advance(opening, first -. origin, None, None)
    let repeatAt = repeat -. origin
    [repeatAt -. 30000.0, repeatAt +. 100.0, repeatAt +. 29999.0]->Array.forEach(
      observedAt => {
        contains(
          upcoming(TimelineReplay.advance(rotation, observedAt, Some("Ability"), Some(effect))),
          someObject({"eventId": `${boss}/rotation/${nextId}`, "remainingMs": delay}),
        )
      },
    )
    [repeatAt -. 30001.0, repeatAt +. 30000.0]->Array.forEach(
      observedAt => {
        let outside = TimelineReplay.advance(rotation, observedAt, Some("Ability"), Some(effect))
        equal(outside.scopes->Array.map(({id}) => id), rotation.scopes->Array.map(({id}) => id))
      },
    )
    let projectedTail = {"eventId": `${boss}/rotation/${tailId}`, "remainingMs": delay -. 100.0}
    contains(
      upcoming(TimelineReplay.advance(rotation, repeatAt +. 100.0, None, None)),
      someObject(projectedTail),
    )
    contains(
      upcoming(
        TimelineReplay.advance(
          rotation,
          repeatAt +. 100.0,
          Some("Ability"),
          Some(dict{"id": anchor, "source": "Other"}),
        ),
      ),
      someObject(projectedTail),
    )
  })
)

[206300.0, 208400.0]->Array.forEach(atMs =>
  check(
    "the-aetherfont",
    `corrects Octomammoth's first rotation from Breathstroke at ${Driver.text(atMs)}ms`,
    () => {
      let opening = TimelineReplay.advance(fresh, 0.0, Some("SystemLogMessage"), Some(seal("10CF")))
      let clock = TimelineReplay.advance(
        opening,
        atMs,
        Some("Ability"),
        Some(dict{"id": "86F7", "source": "Octomammoth"}),
      )
      equal(clock.TimelineState.phaseId, Some("octomammoth/rotation"))
      contains(
        upcoming(clock),
        someObject({"eventId": "octomammoth/rotation/saline-spit-12136", "remainingMs": 5300.0}),
      )
    },
  )
)

check(
  "the-aetherfont",
  "realigns Octomammoth's first rotation when Clearout follows an early Breathstroke",
  () => {
    let opening = TimelineReplay.advance(fresh, 0.0, Some("SystemLogMessage"), Some(seal("10CF")))
    let breathstroke = TimelineReplay.advance(
      opening,
      206300.0,
      Some("Ability"),
      Some(dict{"id": "86F7", "source": "Octomammoth"}),
    )
    let clearout = TimelineReplay.advance(
      breathstroke,
      207100.0,
      Some("Ability"),
      Some(dict{"id": "8244", "source": "Mammoth Tentacle"}),
    )
    contains(
      upcoming(clearout),
      someObject({"eventId": "octomammoth/rotation/saline-spit-12136", "remainingMs": 5300.0}),
    )
  },
)

let player: Input.actor = {id: "10000001", name: "Player"}
let ally: Input.actor = {id: "10000002", name: "Ally"}
let arkas: Input.actor = {id: "40000001", name: "Arkas"}
let lyngbakr: Input.actor = {id: "40000002", name: "Lyngbakr"}
let octomammoth: Input.actor = {id: "40000003", name: "Octomammoth"}
let start = (~logLanguage="en", ()) => {
  let driver = createDriver(registration, "aetherfont", Some(logLanguage), None)
  driver.next(Driver.wire(Input.zone(1.0, 0.0, "466")))->ignore
  driver.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 1.0,
      "playerId": player.id,
      "job": JobIds.jobIds.whm->Int.toFloat,
    }),
  )->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  driver
}
check(
  "the-aetherfont",
  "keeps independent warnings when repeating openers arrive without a seal",
  () => {
    let run = start()
    partial(
      run.log(5000.0, Input.cast("823A", lyngbakr, None, None)).alerts,
      [{"messageKey": "global.aoe"}],
    )
    run.log(10000.0, Input.action("823A", lyngbakr, None))->ignore
    partial(
      run.log(15000.0, Input.cast("824C", octomammoth, None, None)).alerts,
      [{"messageKey": "global.aoe"}],
    )
    run.log(20000.0, Input.action("824C", octomammoth, None))->ignore
    run.log(25000.0, Input.action("8254", arkas, None))->ignore
    equal(run.upcoming(), [])
  },
)

(
  [
    {
      packet: "cast",
      line: Input.cast("872D", arkas, None, None),
      eventId: "battle-cry-5100",
      delay: 5000.0,
    },
    {
      packet: "single-target effect",
      line: Input.action("872D", arkas, None),
      eventId: "lightning-leap-5213",
      delay: 11300.0,
    },
    {
      packet: "multi-target effect",
      line: Input.action("872D", arkas, Some({targetIndex: 0.0, targetCount: 4.0})),
      eventId: "lightning-leap-5213",
      delay: 11300.0,
    },
  ]: array<openingSignal>
)->Array.forEach(({packet, line, eventId, delay}) =>
  check(
    "the-aetherfont",
    `recovers the source clock on Arkas's opening Battle Cry ${packet}`,
    () => {
      let run = start()
      equal(observedPhase(run.log(5000.0, line)), Some("arkas/opening"))
      contains(
        run.upcoming(),
        someObject({"id": `arkas/opening/${Driver.text(eventId)}`, "remainingMs": delay}),
      )
      equal(run.failures, [])
    },
  )
)

check(
  "the-aetherfont",
  "recovers Arkas's initial clock when only a later effect row survives",
  () => {
    let run = start()
    let laterTarget = Input.action("872D", arkas, Some({targetIndex: 1.0, targetCount: 4.0}))
    equal(observedPhase(run.log(5000.0, laterTarget)), Some("arkas/opening"))
    contains(
      run.upcoming(),
      someObject({"id": "arkas/opening/lightning-leap-5213", "remainingMs": 11300.0}),
    )
  },
)

check("the-aetherfont", "can move from a stale Lyngbakr clock on the unique Battle Cry", () => {
  let run = start()
  run.log(100.0, "SystemLogMessage 29:80000001:7DC:0:10CD:F")->ignore
  run.tick(300000.0)->ignore
  let result = run.log(301000.0, Input.action("872D", arkas, None))
  equal(observedPhase(result), Some("arkas/opening"))
  contains(
    run.upcoming(),
    someObject({"id": "arkas/opening/lightning-leap-5213", "remainingMs": 11300.0}),
  )
})

[20000.0, 90000.0]->Array.forEach(atMs =>
  check(
    "the-aetherfont",
    `anchors a new seal at ${Driver.text(atMs)} without the preceding wipe or exit`,
    () => {
      let run = start()
      let arenaSeal = "SystemLogMessage 29:80000001:7DC:0:10CD:F"
      run.log(100.0, arenaSeal)->ignore
      equal(observedPhase(run.log(atMs, arenaSeal)), Some("lyngbakr/opening"))
      contains(
        run.upcoming(),
        someObject({"id": "lyngbakr/opening/upsweep-1113", "remainingMs": 11300.0}),
      )
      run.log(atMs +. 100.0, "260 104:0:0:0:0")->ignore
      equal(run.upcoming(), [])
    },
  )
)

[true, false]->Array.forEach(firstPresent =>
  check(
    "the-aetherfont",
    `warns once for Electrify with first target present=${Driver.text(firstPresent)}`,
    () => {
      let run = start()
      if firstPresent {
        run.log(1000.0, Input.action("8256", arkas, None))->ignore
      }
      let laterHit = () => Input.action("8256", arkas, Some({targetIndex: 2.0, targetCount: 4.0}))
      let laterTarget = laterHit()
      run.log(1001.0, laterTarget)->ignore
      run.log(1002.0, laterTarget)->ignore
      partial(
        run.alerts,
        [
          {
            "messageKey": "global.getOut",
            "severity": "alert",
            "dueMs": firstPresent ? 1000.0 : 1001.0,
          },
        ],
      )
      equal(run.log(17999.0, laterTarget).alerts, [])
      partial(run.log(18000.0, laterHit()).alerts, [{"messageKey": "global.getOut"}])
    },
  )
)

check(
  "the-aetherfont",
  "matches localized Arkas and distinguishes the source's cast and target variants",
  () => {
    let run = start(~logLanguage="ko", ())
    let localizedArkas: Input.actor = {...arkas, name: "아르카스"}
    partial(
      run.log(1000.0, Input.cast("8254", localizedArkas, None, None)).alerts,
      [{"messageKey": "aoeGetMiddle", "severity": "alert"}],
    )
    partial(
      run.log(2000.0, Input.cast("823D", lyngbakr, None, None)).alerts,
      [{"messageKey": "global.spread", "durationMs": 8000.0}],
    )
    equal(run.log(3000.0, Input.cast("8684", octomammoth, Some(ally), None)).alerts, [])
    partial(
      run.log(4000.0, Input.cast("8684", octomammoth, Some(player), None)).alerts,
      [{"messageKey": "global.spread"}],
    )
    equal(run.failures, [])
  },
)

checkAsync("the-aetherfont", "renders the source's frequency sizes in both languages", async () => {
  let locale = await ContentRuntime.createI18n("en", registration.catalogs)
  equal(
    translatedTimeline(locale, "Explosive Frequency (big)", Some({language: "en"})),
    Some("Explosive Frequency (big)"),
  )
  equal(
    translatedTimeline(locale, "Explosive Frequency (big)", Some({language: "ko"})),
    Some("공진 대작렬 (큰)"),
  )
  equal(
    translatedTimeline(locale, "Resonant Frequency (small)", Some({language: "ko"})),
    Some("공진 작렬 (작은)"),
  )
})
