open EncounterTimelineScenario
type chasmCase = {priority: option<string>, key: string, en: string, ko: string}
let registration = registration("dt-trial-zoraal-ja-ex")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Zoraal Ja"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~language="en", ~priority=?, ()) => {
  let options = Dict.make()
  priority->Option.forEach(priority =>
    options->Dict.set("dt-trial-zoraal-ja-ex.chasmVollokPriority", priority)
  )
  let run = createDriver(entry, "zoraal-ja-ex", Some(language), Some(options))
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4B1")))->ignore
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
let sword = (id, ability, x, y) => {
  `StartsCasting 14:${id}:Fang:${ability}:Sword:E0000000::1.50:${Driver.text(x)}:${Driver.text(
      y,
    )}:0:0`
}
let map = (flags, location) => {
  `257 101:800375A9:${flags}:${location}:F3:0000`
}
let outerTilePositions = [
  (96.0, 93.0),
  (104.0, 93.0),
  (93.0, 96.0),
  (107.0, 96.0),
  (93.0, 104.0),
  (107.0, 104.0),
  (96.0, 107.0),
  (104.0, 107.0),
]
let collectOuterSwords = (run: Driver.driver, start, count) => {
  outerTilePositions
  ->Array.slice(~start=0, ~end=Int.fromFloat(count))
  ->Array.forEachWithIndex(((x, y), ordinal) => {
    let index = Int.toFloat(ordinal)
    let mirrorY = y < 100.0 ? y -. 21.21 : y +. 21.21
    run.log(
      start +. index *. 10.0,
      sword("4000001" ++ Driver.text(index), "9399", x -. 21.21, mirrorY),
    )->ignore
  })
}
check("zoraal-ja-ex", "starts on observed combat entry and lets a wipe clear the timeline", () => {
  let run = driver()
  equal(running(run.log(100.0, "260 104:0:1:0:1")), Some(false))
  run.log(200.0, "260 104:0:0:1:0")->ignore
  equal(
    timelineFrame(run.log(300.0, "260 104:0:1:0:1"))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/main"),
  )
  partial(at(run.upcoming(), 0), {"id": "fight/main/actualize-160", "remainingMs": 16000.0})
  run.log(400.0, wipe)->ignore
  equal(run.upcoming(), [])
})

[
  ("938F", "/vollok-3155", 11100.0),
  ("939F", "/siege-of-vollok-walls-of-vollok-4287", 2800.0),
]->Array.forEach(((ability, next, remainingMs)) =>
  check(
    "zoraal-ja-ex",
    `recovers the schedule from ${ability} but ignores a recurring raidwide`,
    () => {
      let run = driver(~language="ko", ())
      let source: Input.actor = {...boss, name: "조라쟈"}
      equal(running(run.log(100.0, Input.action("9398", source, None))), Some(false))
      let aoe = Input.action(ability, source, None)->String.replaceRegExp(/^21\|/, "22|")
      equal(
        timelineFrame(run.log(1000.0, aoe))->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("fight/main"),
      )
      equal(remaining(run, next), Some(remainingMs))
    },
  )
)

(
  [
    {priority: None, key: "insideWest", en: "Inner West Diamond", ko: "안 왼쪽 칸"},
    {
      priority: Some("north"),
      key: "leanCornerN",
      en: "North Corner Diamond - Lean West",
      ko: "북쪽 구석 칸 - 왼쪽",
    },
    {
      priority: Some("south"),
      key: "leanCornerS",
      en: "South Corner Diamond - Lean West",
      ko: "남쪽 구석 칸 - 왼쪽",
    },
    {
      priority: Some("northSouth"),
      key: "leanCornerNS",
      en: "North/South Corner Diamonds - Lean West",
      ko: "남/북쪽 구석 칸 - 왼쪽",
    },
  ]: array<chasmCase>
)->Array.forEach(({priority, key, en, ko}) =>
  checkAsync(
    "zoraal-ja-ex",
    `applies the ${Driver.text(priority)} Chasm priority to eight distinct unsafe tiles`,
    async () => {
      let run = driver(~priority?, ())
      run.log(100.0, Input.cast("9397", boss, None, None))->ignore
      collectOuterSwords(run, 200.0, 8.0)->ignore
      let alert = at(run.log(300.0, Input.cast("9368", boss, None, None)).alerts, 0)
      equal(run.failures, [])
      partial(alert, {"messageKey": key, "speechKey": key, "durationMs": 6000.0, "dueMs": 300.0})
      let (english, korean) = await Promise.all2((
        ContentRuntime.createI18n("en", entry.catalogs),
        ContentRuntime.createI18n("ko", entry.catalogs),
      ))
      equal(translatedMessage(english, key, Some({values: ?renderValues(alert)})), Some(en))
      equal(translatedMessage(korean, key, Some({values: ?renderValues(alert)})), Some(ko))
    },
  )
)

check(
  "zoraal-ja-ex",
  "keeps incomplete Chasm evidence silent, then resolves the later no-cleave version one second after its first sword",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("9397", boss, None, None))->ignore
    collectOuterSwords(run, 200.0, 7.0)->ignore
    equal(run.log(300.0, Input.cast("9368", boss, None, None)).alerts, [])
    run.log(400.0, Input.action("939F", boss, None))->ignore
    run.log(1000.0, Input.cast("9397", boss, None, None))->ignore
    collectOuterSwords(run, 1100.0, 8.0)->ignore
    equal(run.tick(2099.0).alerts, [])
    partial(
      run.tick(2100.0).alerts,
      [{"messageKey": "allInside", "durationMs": 6000.0, "dueMs": 2100.0}],
    )
  },
)

[
  ("05", "03", 129.98, 126.98, "fire"),
  ("08", "03", 129.98, 126.98, "wind"),
  ("05", "02", 126.98, 129.98, "fire"),
  ("08", "02", 126.98, 129.98, "wind"),
]->Array.forEach(((north, south, x, y, effect)) =>
  checkAsync(
    "zoraal-ja-ex",
    `combines Forged Track layout ${north}/${south} with observed swords at 600 ms`,
    async () => {
      let run = driver()
      run.log(100.0, Input.cast("9397", boss, None, None))->ignore
      run.log(200.0, map("00020001", north))->ignore
      run.log(210.0, map("02000100", south))->ignore
      run.log(300.0, Input.cast("935F", boss, None, None))->ignore
      run.log(500.0, sword("40000030", "939C", x, y))->ignore
      run.log(650.0, sword("40000031", "939C", 77.02, 66.02))->ignore
      equal(run.tick(899.0).alerts, [])
      let alert = at(run.tick(900.0).alerts, 0)
      partial(
        alert,
        {
          "messageKey": "forgedTrack",
          "speechKey": "forgedTrack",
          "durationMs": 9000.0,
          "dueMs": 900.0,
          "values": {"effect": effect, "platform": "southwest", "tile": "right"},
        },
      )
      let i18n = await ContentRuntime.createI18n("en", entry.catalogs)
      let movement = effect == "fire" ? "Go Far" : "Knockback"
      equal(
        translatedMessage(i18n, "forgedTrack", Some({values: ?renderValues(alert)})),
        Some(Driver.text(movement) ++ " Southwest + Inside Right (Facing Boss) =>"),
      )
    },
  )
)

check(
  "zoraal-ja-ex",
  "uses Forged Track's generic fallback when a layout is missing and consumes the evidence",
  () => {
    let run = driver(~language="ko", ())
    run.log(100.0, Input.cast("9397", boss, None, None))->ignore
    run.log(200.0, map("00020001", "05"))->ignore
    run.log(300.0, Input.cast("935F", boss, None, None))->ignore
    run.log(500.0, sword("40000030", "939C", 129.98, 126.98))->ignore
    run.log(650.0, sword("40000031", "939C", 77.02, 66.02))->ignore
    partial(run.tick(900.0).alerts, [{"messageKey": "avoidSwords", "dueMs": 900.0}])
    run.log(1000.0, map("02000100", "03"))->ignore
    run.log(1100.0, Input.cast("935F", boss, None, None))->ignore
    partial(run.tick(1700.0).alerts, [{"messageKey": "avoidSwords", "dueMs": 1700.0}])
  },
)

type drumCase = {target: Input.actor, drum: string, spread: string, move: string}
(
  [
    {target: player, drum: "enumOnYou", spread: "spreadLeft", move: "stay"},
    {target: other, drum: "enumKnockback", spread: "spreadRight", move: "goAcross"},
  ]: array<drumCase>
)->Array.forEach(({target, drum, spread, move}) =>
  check(
    "zoraal-ja-ex",
    `selects ${Driver.text(spread)} and ${Driver.text(move)} from the observed Drum target`,
    () => {
      let run = driver()
      run.log(100.0, Input.cast("938F", boss, Some(target), None))->ignore
      equal(run.tick(399.0).alerts, [])
      partial(run.tick(400.0).alerts, [{"messageKey": drum, "dueMs": 400.0}])
      run.log(500.0, sword("40000040", "9393", 105.0, 100.0))->ignore
      run.log(550.0, sword("40000041", "9393", 78.79, 67.79))->ignore
      partial(run.tick(700.0).alerts, [{"messageKey": spread, "dueMs": 700.0}])
      partial(
        run.log(800.0, Input.cast("999A", boss, None, None)).alerts,
        [{"messageKey": "frontRightKnockaround", "values": {"movement": move}}],
      )
    },
  )
)

check(
  "zoraal-ja-ex",
  "gives the boss-relative dodge but omits the platform move when Drum targets were missed",
  () => {
    let run = driver()
    run.log(100.0, Input.action("938F", boss, None))->ignore
    partial(
      run.log(200.0, Input.cast("999C", boss, None, None)).alerts,
      [{"messageKey": "backLeft", "dueMs": 200.0}],
    )
  },
)

check(
  "zoraal-ja-ex",
  "uses the long personal wind debuff for chains and ignores the short or other player's debuff",
  () => {
    let run = driver()
    let chains = Input.gain("301", boss, player, None, None)
    run.log(100.0, Input.action("938F", boss, None))->ignore
    run.log(200.0, Input.gain("830", boss, other, Some("00"), Some(46.0)))->ignore
    run.log(300.0, Input.gain("830", boss, player, Some("00"), Some(8.0)))->ignore
    partial(run.log(400.0, chains).alerts, [{"messageKey": "chainsGoAcross"}])
    run.log(500.0, Input.gain("830", boss, player, Some("00"), Some(46.0)))->ignore
    partial(run.log(600.0, chains).alerts, [{"messageKey": "chainsStay"}])
    run.log(700.0, wipe)->ignore
    partial(run.log(800.0, chains).alerts, [{"messageKey": "chainsGoAcross"}])
  },
)

check("zoraal-ja-ex", "a late personal Drum cast does not change the following assignment", () => {
  let run = driver()
  let drum = target => Input.cast("938F", boss, Some(target), None)
  run.log(100.0, drum(other))->ignore
  partial(run.tick(400.0).alerts, [{"messageKey": "enumKnockback"}])
  run.log(450.0, drum(player))->ignore
  run.log(3000.0, drum(other))->ignore
  partial(run.tick(3300.0).alerts, [{"messageKey": "enumKnockback"}])
  run.log(5000.0, drum(other))->ignore
  run.log(5200.0, drum(player))->ignore
  partial(run.tick(5300.0).alerts, [{"messageKey": "enumOnYou"}])
})

check(
  "zoraal-ja-ex",
  "a Drum without any known recipient clears the prior platform assignment",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("938F", boss, Some(player), None))->ignore
    partial(run.tick(400.0).alerts, [{"messageKey": "enumOnYou"}])
    run.log(3000.0, Input.cast("938F", boss, None, None))->ignore
    equal(run.tick(3300.0).alerts, [])
    partial(run.session.sharedState, {"drumFar": Null.null})
  },
)

["9397", "939F"]->Array.forEach(ability =>
  check("zoraal-ja-ex", `late ${ability} targets cannot undo a newer Drum assignment`, () => {
    let run = driver()
    let resolution = index =>
      Input.action(
        ability,
        boss,
        Some({target: other, actionSequence: "DE01", targetCount: 2.0, targetIndex: index}),
      )
    run.log(100.0, resolution(1.0))->ignore
    run.log(200.0, Input.cast("938F", boss, Some(player), None))->ignore
    partial(run.tick(500.0).alerts, [{"messageKey": "enumOnYou"}])
    run.log(510.0, resolution(0.0))->ignore
    partial(
      run.log(600.0, Input.cast("999A", boss, None, None)).alerts,
      [{"messageKey": "frontRightKnockaround", "values": {"movement": "stay"}}],
    )
  })
)

check(
  "zoraal-ja-ex",
  "recovery clears a pending side while a later circuit accepts a new one",
  () => {
    let run = driver()
    let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
    cast(100.0, "936B")
    cast(200.0, "93A0")
    run.log(499.0, Input.action("939F", boss, None))->ignore
    partial(run.tick(500.0).alerts, [{"messageKey": "global.getIn"}])
    cast(600.0, "93A1")
    cast(899.0, "936C")
    partial(run.tick(900.0).alerts, [{"messageKey": "outRight"}])
    cast(1000.0, "93A1")
    partial(run.tick(1300.0).alerts, [{"messageKey": "global.getOut"}])
  },
)
