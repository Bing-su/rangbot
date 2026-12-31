open FieldContentScenario
let registration = registration("dt-eureka-occult-crescent-south-horn")
let south = registration
let director = id => Driver.text("Director 21:80034E6C:80000014:" ++ id) ++ ":00:00:00"
let boss = (name): Input.actor => {id: "40000001", name}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let inZone = (~language="en", ()) => {
  let run = createDriver(south, "south-horn", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4E4")))->ignore
  run
}
[("en", "Death Claw"), ("ko", "죽음손아귀")]->Array.forEach(((language, name)) =>
  check(
    "occult-crescent-south-horn",
    `waits for the ${language} encounter and recovers without a combat edge`,
    () => {
      let run = inZone(~language, ())
      run.log(100.0, director("0330"))->ignore
      equal(observedPhase(run.tick(120000.0)), Some("crawling-death/waiting"))
      equal(run.upcoming(), [])
      run.log(120100.0, Input.cast("A174", boss(name), None, None))->ignore
      equal(observedPhase(run.session), Some("crawling-death/opening"))
      equal(
        run.upcoming()
        ->Array.find(row => row.id->String.includes("/dirty-nails-"))
        ->Option.map(row => row.remainingMs),
        Some(5100.0),
      )
      run.log(195800.0, Input.action("A15E", boss(name), None))->ignore
      equal(observedPhase(run.session), Some("crawling-death/rotation"))
      run.log(362000.0, Input.action("A15E", boss(name), None))->ignore
      equal(remaining(run, "/lethal-nails-31883"), Some(8500.0))
      run.log(363000.0, director("00"))->ignore
      equal(running(run.session), Some(false))
      equal(run.upcoming(), [])
    },
  )
)

[
  ("A146", "aero-tutorial", "ancient-aero-iii", "ancient-stone-iii", 45900.0),
  ("A148", "stone-tutorial", "ancient-stone-iii", "ancient-aero-iii", 45300.0),
]->Array.forEach(((castId, step, first, second, join)) =>
  check(
    "occult-crescent-south-horn",
    `selects Eternal Watch's ${castId} order and converges on Holy Blaze`,
    () => {
      let run = inZone()
      let lion = boss("Repaired Lion")
      run.log(100.0, director("329"))->ignore
      run.log(150.0, "260 104:0:0:1:0")->ignore
      run.log(200.0, "260 104:0:1:0:1")->ignore
      equal(observedPhase(run.session), Some("eternal-watch/opening"))
      run.log(30000.0, Input.cast(castId, lion, None, None))->ignore
      equal(observedPhase(run.session), Some("eternal-watch/" ++ step))
      equal(
        run.upcoming()
        ->Array.filter(
          ({id}) => id->String.startsWith(Driver.text("eternal-watch/" ++ step) ++ "/ancient-"),
        )
        ->Array.map(
          ({id}) =>
            id
            ->String.split("/")
            ->Array.at(-1)
            ->Option.map(text => text->String.replaceRegExp(/-\d+$/, "")),
        ),
        [first, second],
      )
      run.log(join +. 100.0, Input.cast("A151", lion, None, None))->ignore
      equal(observedPhase(run.session), Some("eternal-watch/stone-aero-tutorial-end"))
      equal(remaining(run, "/holy-blaze-53496"), Some(4000.0))
    },
  )
)

check(
  "occult-crescent-south-horn",
  "recovers Eternal Watch at Holy Blaze after a missed branch",
  () => {
    let run = inZone()
    let lion = boss("Repaired Lion")
    run.log(100.0, director("329"))->ignore
    run.log(17300.0, Input.cast("A13F", lion, None, None))->ignore
    run.log(45800.0, Input.cast("A151", lion, None, None))->ignore
    equal(observedPhase(run.session), Some("eternal-watch/stone-aero-tutorial-end"))
    equal(remaining(run, "/holy-blaze-53496"), Some(4000.0))
  },
)

checkAsync(
  "occult-crescent-south-horn",
  "uses the local phantom level for each dispel and preserves it across CE changes",
  async () => {
    let run = inZone(~language="ko", ())
    let berserker = boss("초승달 광전사")
    let garula = boss("네오 가루라")
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": 24.0,
      }),
    )->ignore
    run.log(100.0, director("348"))->ignore
    run.log(200.0, Input.gain("110D", other, other, Some("804"), None))->ignore
    run.log(250.0, Input.gain("110D", player, player, Some("803"), None))->ignore
    equal(run.log(300.0, Input.gain("3D", berserker, berserker, None, None)).alerts, [])
    run.log(400.0, Input.gain("110D", player, player, Some("804"), None))->ignore
    partial(
      run.log(500.0, Input.gain("3D", berserker, berserker, None, None)).alerts,
      [{"messageKey": "dispel", "dueMs": 500.0}],
    )
    run.log(550.0, director("0000"))->ignore
    equal(running(run.session), Some(false))
    run.log(600.0, director("327"))->ignore
    let alert = at(run.log(700.0, Input.gain("489", garula, garula, None, None)).alerts, 0)
    partial(alert, {"messageKey": "dispel", "dueMs": 700.0})
    equal(
      translatedMessage(
        await ContentRuntime.createI18n("ko", south.catalogs),
        "dispel",
        Some({values: dict{"name": ContentRuntime.Text(garula.name)}}),
      ),
      Some("네오 가루라 버프 해제"),
    )
  },
)

check(
  "occult-crescent-south-horn",
  "reads the last wedge through the original 300ms Sisyphus deadline and clears it on exit",
  () => {
    let run = inZone()
    let sisyphus = boss("Sisyphus")
    run.log(100.0, director("32A"))->ignore
    run.log(200.0, Input.cast("A3FC", sisyphus, None, None))->ignore
    let wedge = Input.cast("A3FA", sisyphus, None, None)
    partial(run.log(350.0, wedge).alerts, [{"messageKey": "memory.intercards"}])
    equal(run.tick(499.0).alerts, [])
    partial(
      run.tick(500.0).alerts,
      [
        {
          "messageKey": "memoryCombined",
          "dueMs": 500.0,
          "values": {"place": "out", "wedge": "intercards"},
        },
      ],
    )
    run.log(600.0, Input.cast("A3FD", sisyphus, None, None))->ignore
    run.log(700.0, "SystemLogMessage 29:00:7DE:00:00:00")->ignore
    equal(run.tick(900.0).alerts, [])
    equal(running(run.session), Some(false))
    run.log(1000.0, director("32A"))->ignore
    equal(
      run.session.sharedState->Option.flatMap(state => state->Dict.get("sisyphusWedge")),
      Some("unknown"),
    )
    equal(run.failures, [])
  },
)

let roomSeal = room => Driver.text("SystemLogMessage 29:00:7DC:00:" ++ room) ++ ":00"
check(
  "occult-crescent-south-horn",
  "enters Demon Tablet from its seal and corrects two-second enrage repetitions",
  () => {
    let run = inZone()
    let tablet = boss("Demon Tablet")
    run.log(100.0, roomSeal("1450"))->ignore
    equal(observedPhase(run.session), Some("demon-tablet/opening"))
    equal(remaining(run, "/demonic-dark-ii-200091"), Some(9100.0))
    run.log(397700.0, Input.action("A30C", tablet, None))->ignore
    equal(observedPhase(run.session), Some("demon-tablet/enrage"))
    run.log(400200.0, Input.action("A30C", tablet, None))->ignore
    equal(remaining(run, "/end-of-history-enrage-203984"), Some(800.0))
  },
)

[("en", "Phobos"), ("ko", "포보스")]->Array.forEach(((language, name)) =>
  check(
    "occult-crescent-south-horn",
    `recovers the ${language} Dead Stars opener and takes the early clear`,
    () => {
      let run = inZone(~language, ())
      let phobos = boss(name)
      run.log(100.0, Input.cast("A5FC", phobos, None, None))->ignore
      equal(observedPhase(run.session), Some("dead-stars/opening"))
      equal(remaining(run, "/decisive-battle-300165"), Some(6000.0))
      run.log(350000.0, Input.cast("A5F7", phobos, None, None))->ignore
      equal(observedPhase(run.session), Some("dead-stars/cleared"))
      equal(remaining(run, "/return-clear-306060"), Some(6000.0))
    },
  )
)

check(
  "occult-crescent-south-horn",
  "recovers Marble Dragon's add phase without inferring the missing blizzard order",
  () => {
    let run = inZone()
    run.log(12000.0, Input.action("76D3", boss("Marble Dragon"), None))->ignore
    equal(observedPhase(run.session), Some("marble-dragon/adds"))
    equal(remaining(run, "/imitation-rain-506223"), Some(2000.0))
  },
)

[
  ("76D3", 120300.0, "/imitation-rain-506223", 2000.0),
  ("77E7", 223700.0, "/imitation-rain-507258", 2100.0),
]->Array.forEach(((ability, at, event, lead)) =>
  check(
    "occult-crescent-south-horn",
    `recovers Marble Dragon from ${ability} with the opening timeline still active`,
    () => {
      let run = inZone()
      run.log(100.0, roomSeal("1452"))->ignore
      equal(observedPhase(run.session), Some("marble-dragon/opening"))
      run.log(at, Input.action(ability, boss("Marble Dragon"), None))->ignore
      equal(observedPhase(run.session), Some("marble-dragon/adds"))
      equal(remaining(run, event), Some(lead))
    },
  )
)

check("occult-crescent-south-horn", "preserves Magitaur's seven-second Rune Axe notice", () => {
  let run = inZone()
  let magitaur = boss("Magitaur")
  run.log(100.0, roomSeal("1453"))->ignore
  run.log(59200.0, Input.cast("A247", magitaur, None, None))->ignore
  run.log(85100.0, Input.action("A265", magitaur, None))->ignore
  run.log(139100.0, Input.cast("A24B", magitaur, None, None))->ignore
  run.log(161800.0, Input.action("A247", magitaur, None))->ignore
  equal(observedPhase(run.session), Some("magitaur/staff-end"))
  equal(run.tick(197999.0).alerts, [])
  partial(run.tick(198000.0).alerts, [{"dueMs": 198000.0, "messageKey": "runeAxeSquare"}])
})

check(
  "occult-crescent-south-horn",
  "spends a wedge only on the first Resounding Memory deadline",
  () => {
    let run = inZone()
    let sisyphus = boss("Sisyphus")
    run.log(100.0, director("32A"))->ignore
    run.log(200.0, Input.cast("A3FA", sisyphus, None, None))->ignore
    run.log(300.0, Input.cast("A3FC", sisyphus, None, None))->ignore
    partial(
      run.tick(600.0).alerts,
      [{"messageKey": "memoryCombined", "values": {"place": "out", "wedge": "intercards"}}],
    )
    run.log(700.0, Input.cast("A3FD", sisyphus, None, None))->ignore
    partial(
      run.tick(1000.0).alerts,
      [{"messageKey": "memoryCombined", "values": {"place": "in", "wedge": "unknown"}}],
    )
  },
)

[
  ("A7BF", "global.rightThenLeft", "global.goLeft"),
  ("A7C0", "global.leftThenRight", "global.goRight"),
]->Array.forEach(((id, preview, followup)) =>
  check(
    "occult-crescent-south-horn",
    `pairs the Manticore hammer preview and impact for ${id}`,
    () => {
      let run = inZone()
      let tower = boss("Tower Manticore")
      partial(run.log(100.0, Input.cast(id, tower, None, None)).alerts, [{"messageKey": preview}])
      partial(run.log(2000.0, Input.action(id, tower, None)).alerts, [{"messageKey": followup}])
    },
  )
)
