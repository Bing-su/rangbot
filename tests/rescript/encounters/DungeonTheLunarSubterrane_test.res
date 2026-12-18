open EndwalkerDungeonScenario
let entry = registration("ew-dungeon-the-lunar-subterrane")
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other Player"}
let elf: Input.actor = {id: "40000001", name: "Dark Elf"}
let antlion: Input.actor = {id: "40000002", name: "Damcyan Antlion"}
let staff: Input.actor = {id: "40000004", name: "Hexing Staff"}
let durante: Input.actor = {id: "40000006", name: "Durante"}
let orb: Input.actor = {id: "40000007", name: "Aetheric Charge"}
let seal = arena => `SystemLogMessage 29:80000001:7DC:0:${arena}:F`
let wipe = "SystemLogMessage 29:80000001:7DE:0:1155:F"
let exit = "260 104:0:0:0:1"
let confluence = Input.cast("8985", elf, None, None)
let fount = () => Input.action("88BB", durante, None)
let unsplit = Input.action("88BE", orb, None)
let grace = Input.cast("8C2A", durante, Some(other), None)
let contrapasso = Input.action("8C41", durante, None)
let splitExplosion = Input.action("88BD", durante, None)
let coordinate = value => value->Option.mapOr("", value => Float.toString(value))
let staffCast = (id, x: option<float>, y: option<float>, ~ability="89B6", ()) =>
  Input.cast(ability, {...staff, id}, None, None)->String.replace(
    ":1.50:0:0:0:0",
    `:1.50:${coordinate(x)}:${coordinate(y)}:0:0`,
  )
let orbSpawn = (index, x, y) =>
  `03|2021-04-26T14:11:31.0200000-04:00|4000010${Driver.text(
      index,
    )}|Aetheric Charge|24|46|0000|28|Jenova|0|0|100|100|0|1000|0|0|${coordinate(x)}|${coordinate(
      y,
    )}|0|0|c0e6f1c201e7285884fb6bf107c533ee`
let start = (~logLanguage="en", ~job=JobIds.jobIds.whm->Int.toFloat, ()) => {
  let driver = createDriver(entry, "lunar", Some(logLanguage), None)
  driver.next(Driver.wire(Input.zone(1.0, 0.0, "48C")))->ignore
  driver.next(
    Driver.wire({"kind": "playerSnapshot", "elapsedMs": 1.0, "playerId": player.id, "job": job}),
  )->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  driver
}
[
  ("both inner axes excluded", Some(-405.0), Some(-235.0), "staffSoutheast"),
  ("only the inner row excluded", Some(-413.0), Some(-235.0), "checkStaffLanes"),
  ("empty coordinates", None, None, "checkStaffLanes"),
]->Array.forEach(((_label, x, y, key)) =>
  check("the-lunar-subterrane", `chooses a staff warning with ${_label}`, () => {
    let run = start()
    run.log(100.0, seal("1153"))->ignore
    run.log(15500.0, confluence)->ignore
    run.log(15600.0, staffCast("40000004", x, y, ()))->ignore
    equal(run.tick(15999.0).alerts, [])
    partial(run.tick(16000.0).alerts, [{"messageKey": key, "dueMs": 16000.0}])
    equal(run.failures, [])
  })
)

check(
  "the-lunar-subterrane",
  "can combine the two staff axes without requiring a particular staff count",
  () => {
    let run = start()
    run.log(58000.0, staffCast("40000004", Some(-413.0), Some(-235.0), ~ability="87DF", ()))->ignore
    run.log(58100.0, staffCast("40000005", Some(-397.0), Some(-243.0), ~ability="87DF", ()))->ignore
    run.log(58800.0, confluence)->ignore
    partial(run.tick(59300.0).alerts, [{"messageKey": "staffSouthwest"}])
    equal(run.failures, [])
  },
)

[true, false]->Array.forEach(previousCue =>
  check(
    "the-lunar-subterrane",
    `keeps staff evidence out of the next Confluence with prior cue observed=${Driver.text(
        previousCue,
      )}`,
    () => {
      let run = start()
      if previousCue {
        run.log(15500.0, confluence)->ignore
      }
      run.log(15600.0, staffCast("40000004", Some(-405.0), Some(-235.0), ()))->ignore
      equal(
        run.tick(16000.0).alerts->Array.map(({messageKey}) => messageKey),
        previousCue ? ["staffSoutheast"] : [],
      )
      run.log(58800.0, confluence)->ignore
      partial(run.tick(59300.0).alerts, [{"messageKey": "checkStaffLanes"}])
      equal(run.failures, [])
    },
  )
)

[wipe, exit, seal("1153")]->Array.forEach(boundary =>
  check("the-lunar-subterrane", `drops pending staff advice at ${Driver.text(boundary)}`, () => {
    let run = start()
    run.log(100.0, seal("1153"))->ignore
    run.log(15500.0, confluence)->ignore
    run.log(15600.0, staffCast("40000004", Some(-405.0), Some(-235.0), ()))->ignore
    run.log(15800.0, boundary)->ignore
    equal(run.tick(16000.0).alerts, [])
    equal(run.failures, [])
  })
)

[
  ("both observations", Some(unsplit), Some(grace), "fountMiddle"),
  ("missing explosion", None, Some(grace), "watchOrbs"),
  ("missing Fallen Grace", Some(unsplit), None, "fountMiddle"),
  ("both omitted", None, None, "watchOrbs"),
]->Array.forEach(((_label, explosion, fallenGrace, key)) =>
  check("the-lunar-subterrane", `handles second Forsaken Fount with ${_label}`, () => {
    let run = start()
    run.log(100.0, seal("1155"))->ignore
    run.log(35600.0, fount())->ignore
    partial(run.tick(36600.0).alerts, [{"messageKey": "awayFromOrbs", "dueMs": 36600.0}])
    explosion->Option.forEach(event => run.log(44400.0, event)->ignore)
    fallenGrace->Option.forEach(event => run.log(63200.0, event)->ignore)
    run.log(76200.0, fount())->ignore
    equal(run.tick(77199.0).alerts, [])
    partial(run.tick(77200.0).alerts, [{"messageKey": key, "dueMs": 77200.0}])
    equal(run.failures, [])
  })
)

check(
  "the-lunar-subterrane",
  "does not treat the third Fount as the second when the second summon and split are missing",
  () => {
    let run = start()
    run.log(44400.0, unsplit)->ignore
    run.log(99900.0, fount())->ignore
    partial(run.tick(100900.0).alerts, [{"messageKey": "watchOrbs"}])
    equal(run.failures, [])
  },
)

check(
  "the-lunar-subterrane",
  "keeps the first Fount neutral without a seal and uses the new seal after a retry",
  () => {
    let run = start()
    run.log(35500.0, fount())->ignore
    partial(run.tick(36500.0).alerts, [{"messageKey": "watchOrbs"}])
    run.log(44300.0, unsplit)->ignore
    run.log(63100.0, grace)->ignore
    run.log(90000.0, seal("1155"))->ignore
    run.log(125500.0, fount())->ignore
    partial(run.tick(126500.0).alerts, [{"messageKey": "awayFromOrbs"}])
    equal(run.failures, [])
  },
)

let horizontal = [
  (Some(-12.8), Some(-422.0)),
  (Some(0.0), Some(-422.0)),
  (Some(12.8), Some(-422.0)),
]
let vertical = [(Some(0.0), Some(-409.2)), (Some(0.0), Some(-422.0)), (Some(0.0), Some(-434.8))]
let west = horizontal->Array.concat([(Some(9.15), Some(-431.1)), (Some(3.65), Some(-412.9))])
let east = horizontal->Array.concat([(Some(-9.25), Some(-431.05)), (Some(-3.65), Some(-412.95))])
let north = vertical->Array.concat([(Some(9.05), Some(-412.8)), (Some(-9.05), Some(-418.35))])
let hourglass = vertical->Array.concat([(Some(-9.05), Some(-418.35)), (Some(9.15), Some(-425.55))])
let ambiguous = horizontal->Array.concat([(Some(9.15), Some(-431.1)), (Some(-9.15), Some(-412.9))])
let spawnOrbs = (run: Driver.driver, atMs, positions) => {
  positions->Array.forEachWithIndex(((x, y), ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(atMs +. index, orbSpawn(index, x, y))->ignore
  })
}
[
  ("west from cast despite missing effect", contrapasso, true, west, "global.direction.W"),
  ("east from effect despite missing cast", contrapasso, false, east, "global.direction.E"),
  ("north confirmed by split explosion alone", splitExplosion, false, north, "global.direction.N"),
  ("hourglass", contrapasso, false, hourglass, "fountMiddle"),
  ("ambiguous horizontal sum", contrapasso, false, ambiguous, "watchOrbs"),
  (
    "empty position",
    contrapasso,
    false,
    horizontal->Array.concat([(Some(9.15), Some(-431.1)), (None, Some(-412.9))]),
    "watchOrbs",
  ),
]->Array.forEach(((_label, split, cast, layout, key)) =>
  check("the-lunar-subterrane", `uses a complete later orbs layout for ${_label}`, () => {
    let run = start()
    run.log(94100.0, split)->ignore
    if cast {
      run.log(98300.0, Input.cast("88BB", durante, None, None))->ignore
    }
    spawnOrbs(run, 99799.0, layout)->ignore
    if !cast {
      run.log(99806.0, fount())->ignore
    }
    equal(run.tick(100298.0).alerts, [])
    partial(run.tick(100299.0).alerts, [{"messageKey": key, "dueMs": 100299.0}])
    equal(run.failures, [])
  })
)

check(
  "the-lunar-subterrane",
  "late target rows cannot roll split orbs back to the opening pattern",
  () => {
    let run = start()
    run.log(44400.0, unsplit)->ignore
    run.log(94100.0, contrapasso)->ignore
    run.log(94110.0, unsplit)->ignore
    run.log(99800.0, fount())->ignore
    spawnOrbs(run, 99800.0, east)->ignore
    partial(run.tick(100300.0).alerts, [{"messageKey": "global.direction.E"}])
    equal(run.tick(100800.0).alerts, [])
  },
)

check(
  "the-lunar-subterrane",
  "does not repeat a settled summon when its effect is replayed",
  () => {
    let run = start()
    let summon = fount()
    run.log(100.0, seal("1155"))->ignore
    run.log(35600.0, summon)->ignore
    partial(run.tick(36600.0).alerts, [{"messageKey": "awayFromOrbs"}])
    run.log(36700.0, summon)->ignore
    equal(run.tick(37700.0).alerts, [])
  },
)

check("the-lunar-subterrane", "does not combine missing positions from two summons", () => {
  let run = start()
  run.log(81200.0, contrapasso)->ignore
  run.log(99800.0, fount())->ignore
  spawnOrbs(run, 99800.0, west->Array.slice(~start=0, ~end=-1))->ignore
  equal(run.tick(100300.0).alerts, [])
  run.log(191000.0, fount())->ignore
  run.log(191010.0, orbSpawn(4.0, Some(3.65), Some(-412.9)))->ignore
  equal(run.tick(191510.0).alerts, [])
  equal(run.failures, [])
})

[wipe, exit, seal("1155")]->Array.forEach(boundary =>
  check("the-lunar-subterrane", `drops pending orb advice at ${Driver.text(boundary)}`, () => {
    let run = start()
    run.log(100.0, seal("1155"))->ignore
    run.log(81300.0, contrapasso)->ignore
    run.log(99900.0, fount())->ignore
    spawnOrbs(run, 99900.0, west)->ignore
    run.log(100100.0, boundary)->ignore
    equal(run.tick(100400.0).alerts, [])
    equal(run.failures, [])
  })
)

check(
  "the-lunar-subterrane",
  "withholds geometry without a summons signal or a previously confirmed split",
  () => {
    let noSummon = start()
    noSummon.log(81200.0, contrapasso)->ignore
    spawnOrbs(noSummon, 99800.0, west)->ignore
    equal(noSummon.tick(100300.0).alerts, [])
    let noSplit = start()
    noSplit.log(99800.0, fount())->ignore
    spawnOrbs(noSplit, 99800.0, west)->ignore
    equal(noSplit.tick(100300.0).alerts, [])
    partial(noSplit.tick(100800.0).alerts, [{"messageKey": "watchOrbs"}])
    equal(noSummon.failures->Array.concat(noSplit.failures), [])
  },
)

[
  ("21", {Input.target: player}),
  ("later 22", {Input.target: player, targetIndex: 1.0, targetCount: 4.0}),
]->Array.forEach(((_label, options)) =>
  check("the-lunar-subterrane", `warns for ${_label} on the local Geyser target`, () => {
    let run = start()
    equal(run.log(100.0, Input.action("8806", antlion, Some({target: other}))).alerts, [])
    partial(
      run.log(200.0, Input.action("8806", antlion, Some(options))).alerts,
      [{"messageKey": "global.getOut", "dueMs": 200.0}],
    )
    equal(run.failures, [])
  })
)

check(
  "the-lunar-subterrane",
  "uses the Antipodal target and warns once from later Hard Slash rows",
  () => {
    let run = start()
    partial(
      run.log(130400.0, Input.action("38FC", durante, Some({target: other}))).alerts,
      [{"messageKey": "global.stackOnPlayer", "values": {"player": other.name}}],
    )
    let hit = index => Input.action("88C0", durante, Some({targetIndex: index, targetCount: 4.0}))
    partial(run.log(135400.0, hit(1.0)).alerts, [{"messageKey": "sidesOnWall"}])
    equal(run.log(135401.0, hit(2.0)).alerts, [])
    partial(
      run.log(248400.0, Input.action("88C0", durante, None)).alerts,
      [{"messageKey": "sidesOnWall"}],
    )
    equal(run.failures, [])
  },
)

checkAsync(
  "the-lunar-subterrane",
  "warns in a localized log and renders untranslated or conditional labels cleanly",
  async () => {
    let run = start(~logLanguage="ko", ())
    let darkElf: Input.actor = {...elf, name: "다크 엘프"}
    let opening = run.log(100.0, Input.cast("87DB", darkElf, None, None))
    partial(opening.alerts, [{"messageKey": "blueSquareSafe"}])
    equal(running(opening), Some(false))
    let locale = await ContentRuntime.createI18n("en", entry.catalogs)
    equal(
      translatedMessage(locale, "blueSquareSafe", Some({language: "en"})),
      Some("Blue Square Safe"),
    )
    equal(
      translatedMessage(locale, "blueSquareSafe", Some({language: "ko"})),
      Some("파란색 네모 안전"),
    )
    equal(translatedTimeline(locale, "--north--", Some({language: "en"})), Some("North"))
    equal(translatedTimeline(locale, "--north--", Some({language: "ko"})), Some("북쪽"))
    equal(
      translatedTimeline(locale, "Void Dark II (spread)", Some({language: "ko"})),
      Some("보이드 다라 (산개)"),
    )
    equal(run.failures, [])
  },
)

check(
  "the-lunar-subterrane",
  "antipodal-assault names only the primary target even when it arrives last",
  () => {
    let run = start()
    let (primary, secondary) = Input.twoTargetRows("38FC", durante, "1010")
    equal(run.log(1000.0, secondary).alerts, [])
    partial(run.log(1100.0, primary).alerts, [{"messageKey": "global.stackOnPlayer"}])
  },
)
