module Input = CombatInputFixture
module Driver = EncounterDriver

let id = "dt-deep-dungeon-the-final-verse"
let registration = suffix =>
  switch EncounterRegistry.registry->Array.find(entry => entry.id == id ++ suffix) {
  | Some(entry) => entry
  | None => JsError.throwWithMessage("Missing Final Verse" ++ suffix)
  }

external raw: 'value => unknown = "%identity"
external wire: 'value => Driver.fixture = "%identity"
@val @scope("Object") external merge: ('envelope, 'input) => unknown = "assign"
@get external phaseId: SessionTimelineCues.frame => option<string> = "phaseId"
@send external contains: (Vitest.matcher, 'value) => unit = "toContainEqual"
@module("vite-plus/test")
external asyncTest: (string, Vitest.options, unit => promise<unit>) => unit = "it"

let equal = (actual, expected) => actual->Vitest.expect->Vitest.equal(expected)
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
let grief: Input.actor = {id: "40000001", name: "드높은 비애"}
let eater: Input.actor = {id: "40000002", name: "잠식된 죄식자"}
let player: Input.actor = {id: "10000001", name: "Player"}
let cast = (id, actor) => Input.cast(id, actor, None, None)
let action = (id, actor) => Input.action(id, actor, None)
let effect = (id, source, target, count) => Input.gain(id, source, target, Some(count), None)
let point = (x, y) => Float.toString(x) ++ ":" ++ Float.toString(y)
let coordinates = (id, x, y) =>
  "264 108:40000003:" ++ id ++ ":00000664:1:" ++ point(x, y) ++ ":0:0:1234ABCD"
let driver = (registration: EncounterRegistry.registration, sourceId, zone) => {
  let run = Driver.create({encounter: raw(registration.encounter)}, sourceId, Some("ko"), None)
  run.next(wire(Input.zone(1.0, 0.0, zone)))->ignore
  run.next(
    wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 24,
    }),
  )->ignore
  run
}

module Normal = {
  let entry = registration("")
  let sourceId = "the-final-verse"
  let start = () => driver(entry, sourceId, "50A")
  Vitest.verify("cleanup suppresses duplicate finishers but keeps new telegraphs in 50A", () => {
    let run = start()
    run.log(100.0, action("AC29", eater))->ignore
    equal(run.log(200.0, cast("AC22", eater)).alerts, [])
    run.log(1099.0, action("AC26", grief))->ignore
    matches(
      run.log(1099.0, cast("AC26", grief)).alerts,
      [{"messageKey": "combo", "values": {"first": "middle", "second": "chains"}}],
    )
    run.log(1100.0, action("AC29", eater))->ignore
    equal(run.log(1101.0, cast("AC26", grief)).alerts, [])
  })

  let exaflare = (x, y) => coordinates("AC2E", x, y)
  let wall = (x, y) => "263 107:40000004:AC33:" ++ point(x, y) ++ ":0:0"

  ["50A", "535"]->Array.forEach(zone =>
    Vitest.verify("The Final Verse runs both bosses' triggers in " ++ zone, () => {
      let route: EncounterRouter.route = {
        id: entry.id,
        zoneIds: entry.zoneIds,
        encounter: raw(entry.encounter),
      }
      let first = EncounterRouter.create([route], sourceId, Some({logLanguage: "ko"}))
      let entered = EncounterRouter.router.step(
        first,
        merge({"sourceId": sourceId}, Input.zone(1.0, 0.0, zone)),
      ).state
      let line = Input.log(2.0, 100.0, Input.gain("9F6", eater, grief, None, None))
      let result = EncounterRouter.router.step(
        entered,
        merge({"sourceId": sourceId, "imported": false}, line),
      ).state
      matches(result.session.alerts, [{"messageKey": "bossHpDifference", "severity": "alarm"}])
    })
  )
  Vitest.verify(
    "The Final Verse announces the pair on the second telegraph and clears it on resolution",
    () => {
      let run = start()
      equal(run.log(100.0, cast("AC1D", grief)).alerts, [])
      matches(
        run.log(200.0, cast("AC27", eater)).alerts,
        [
          {
            "messageKey": "combo",
            "durationMs": 9000,
            "values": {"first": "ball", "second": "sides"},
          },
        ],
      )
      run.log(10000.0, action("AC29", eater))->ignore
      equal(run.log(10100.0, cast("AC22", eater)).alerts, [])
      matches(
        run.log(10200.0, cast("AC26", grief)).alerts,
        [{"messageKey": "combo", "values": {"first": "middle", "second": "chains"}}],
      )
    },
  )
  Vitest.verify(
    "The Final Verse replaces the Vengeance warning and keeps the ten-second lead",
    () => {
      let run = start()
      run.log(100.0, Input.gain("11CF", eater, player, Some("00"), Some(14.0)))->ignore
      run.log(2500.0, Input.gain("11D0", grief, player, Some("00"), Some(20.0)))->ignore
      equal(run.tick(4100.0).alerts, [])
      equal(run.tick(12499.0).alerts, [])
      matches(run.tick(12500.0).alerts, [{"messageKey": "refreshVengeance", "dueMs": 12500}])
    },
  )
  Vitest.verify(
    "The Final Verse waits for four distinct exaflare origins before the dodge preview",
    () => {
      let run = start()
      run.log(100.0, action("AC2A", grief))->ignore
      let (primary, late) = Input.twoTargetRows("AC2B", grief, "0011")
      run.log(200.0, primary)->ignore
      let samples = [(-618.0, -288.0), (-618.0, -288.0), (-612.0, -294.0), (-606.0, -300.0)]
      let early =
        samples->Array.flatMapWithIndex(((x, y), index) =>
          run.log(300.0 +. Int.toFloat(index) *. 100.0, exaflare(x, y)).alerts
        )
      equal(early, [])
      run.log(650.0, late)->ignore
      let values = {"frontBack": "front", "leftRight": "right"}
      matches(
        run.log(700.0, exaflare(-599.0, -306.0)).alerts,
        [{"messageKey": "abyssalPreview", "values": values}],
      )
      matches(
        run.log(1000.0, cast("AC2F", grief)).alerts,
        [{"messageKey": "abyssalDodge", "values": values, "durationMs": 16000}],
      )
    },
  )
  Vitest.verify(
    "a front hit closes an incomplete blaze and a new wave discards the old evidence",
    () => {
      let run = start()
      run.log(100.0, action("AC2B", grief))->ignore
      run.log(200.0, exaflare(-618.0, -288.0))->ignore
      run.log(300.0, action("AC2A", grief))->ignore
      run.log(400.0, exaflare(-612.0, -294.0))->ignore
      run.log(500.0, exaflare(-606.0, -300.0))->ignore
      equal(run.log(600.0, exaflare(-599.0, -306.0)).alerts, [])
      matches(
        run.log(700.0, cast("AC2F", grief)).alerts,
        [{"messageKey": "abyssalDodge", "values": {"frontBack": "front", "leftRight": "unknown"}}],
      )
      run.log(2000.0, action("AC2D", grief))->ignore
      run.log(2100.0, exaflare(-618.0, -288.0))->ignore
      run.log(2200.0, exaflare(-612.0, -294.0))->ignore
      run.log(2300.0, exaflare(-606.0, -300.0))->ignore
      equal(run.log(2400.0, exaflare(-599.0, -306.0)).alerts, [])
      matches(
        run.log(2500.0, action("AC2C", grief)).alerts,
        [{"messageKey": "abyssalPreview", "values": {"frontBack": "back", "leftRight": "right"}}],
      )
    },
  )
  [(-595.0, "NNW"), (-605.0, "NNE")]->Array.forEach(((x, safe)) =>
    Vitest.verify(
      "The Final Verse resolves wall rotation from the second distinct bearing for " ++ safe,
      () => {
        let run = start()
        let first = wall(-600.0, -310.0)
        let second = wall(x, -308.66)
        let expected = [{"messageKey": "dodgeWalls", "values": {"direction": safe}}]
        run.log(100.0, first)->ignore
        equal(run.log(150.0, first).alerts, [])
        matches(run.log(200.0, second).alerts, expected)
        equal(run.log(300.0, wall(-590.0, -300.0)).alerts, [])
        run.log(1000.0, action("AC34", eater))->ignore
        equal(run.log(1100.0, first).alerts, [])
        matches(run.log(1200.0, second).alerts, expected)
      },
    )
  )
}

module Quantum = {
  let entry = registration("-quantum")
  let start = () => driver(entry, "final-verse-quantum", "51F")
  Vitest.verify("cleanup suppresses duplicate finishers but keeps new telegraphs in 51F", () => {
    let run = start()
    run.log(100.0, action("AC4E", eater))->ignore
    equal(run.log(200.0, cast("AC47", eater)).alerts, [])
    run.log(1099.0, action("AC4B", grief))->ignore
    matches(
      run.log(1099.0, cast("AC4B", grief)).alerts,
      [{"messageKey": "combo", "values": {"first": "middle", "second": "chains"}}],
    )
    run.log(1100.0, action("AC4E", eater))->ignore
    equal(run.log(1101.0, cast("AC4B", grief)).alerts, [])
  })

  Vitest.verify(
    "Hellish Earth gained during eruption suppression still controls the next call",
    () => {
      let run = start()
      let eruption = cast("AC7C", grief)
      matches(run.log(100.0, eruption).alerts, [{"messageKey": "baitThree"}])
      run.log(300.0, effect("11D6", grief, player, "00"))->ignore
      equal(run.log(7099.0, eruption).alerts, [])
      equal(run.log(7100.0, eruption).alerts, [])
      matches(run.log(14100.0, eruption).alerts, [{"messageKey": "baitThree"}])
      equal(run.failures, [])
    },
  )

  Vitest.verify("delayed Light Drain reads the latest Sin Bearer state", () => {
    let run = start()
    let drain = Input.cast("AC62", grief, None, Some({castTimeSeconds: 6.0}))
    run.log(100.0, drain)->ignore
    run.log(200.0, effect("11D7", grief, player, "01"))->ignore
    matches(run.tick(1100.0).alerts, [{"messageKey": "stayDark"}])
    run.log(2000.0, drain)->ignore
    run.log(
      2100.0,
      `StatusRemove 1E:11D7:Sin Bearer:0.00:${grief.id}:${grief.name}:${player.id}:${player.name}:00:50000:50000`,
    )->ignore
    matches(run.tick(3000.0).alerts, [{"messageKey": "getLight"}])
    equal(run.failures, [])
  })

  Vitest.verify("Quantum lasers consume only the most recent Lashings from Grief", () => {
    let run = start()
    let laser = time => run.log(time, cast("AC81", grief)).alerts
    run.log(100.0, cast("AC7D", grief))->ignore
    run.log(200.0, cast("AC7E", grief))->ignore
    run.log(250.0, cast("AC7D", eater))->ignore
    matches(laser(300.0), [{"messageKey": "avoidLaser", "values": {"side": "right"}}])
    matches(laser(400.0), [{"messageKey": "avoidLaser", "values": {"side": "unknown"}}])
    run.log(500.0, cast("AC7D", grief))->ignore
    matches(laser(600.0), [{"messageKey": "avoidLaser", "values": {"side": "left"}}])
  })

  let startFight = (run: Driver.driver) => {
    run.log(100.0, "260 104:0:0:1:0")->ignore
    run.log(200.0, "260 104:0:1:0:1")->ignore
  }
  let phase = (session: SessionFrame.t) =>
    session.structured->Option.flatMap(structured => phaseId(structured.frame))
  let next = (run: Driver.driver, id) =>
    run.upcoming()
    ->Array.find(row => row.id->String.endsWith(id))
    ->Option.map(row => row.remainingMs)
  let due = (id, atMs) => {"messageKey": id, "dueMs": atMs}

  Vitest.verify(
    "Quantum keeps the original opening prediction until a Blade observation selects a route",
    () => {
      let run = start()
      startFight(run)
      [
        (12600.0, "AC4F", grief),
        (19400.0, "AC53", grief),
        (20600.0, "AC51", grief),
        (27400.0, "AC53", grief),
        (33600.0, "AC59", eater),
        (40300.0, "AC5B", eater),
        (45500.0, "AC6B", grief),
      ]->Array.forEach(((at, id, actor)) => run.log(at, action(id, actor))->ignore)
      run.tick(56400.0)->ignore
      let prediction = "opening/main/blade-prediction-611"
      run.upcoming()->Vitest.expect->contains({"id": prediction, "remainingMs": 4900})
      run.log(56500.0, cast("AC41", grief))->ignore
      let upcoming = run.upcoming()
      equal(upcoming->Array.some(row => row.id == prediction), false)
      upcoming
      ->Vitest.expect
      ->contains({"id": "opening/main/blade/ball-first/ball-of-fire-1071", "remainingMs": 7100})
    },
  )

  [
    ("04", [], "towersThenAoe"),
    ("05", [due("towerLight", 29500)], "towersThenBleed"),
  ]->Array.forEach(((dark, early, late)) =>
    Vitest.verify("Quantum uses distinct offering IDs at both lead times for " ++ dark, () => {
      let run = start()
      startFight(run)
      run.log(300.0, effect("24A", grief, grief, "1E"))->ignore
      run.log(400.0, effect("24A", eater, eater, "1E"))->ignore
      run.log(500.0, effect("11DB", grief, grief, dark))->ignore
      equal(run.tick(29499.0).alerts, [])
      matches(run.tick(29500.0).alerts, early)
      equal(run.tick(41499.0).alerts, [])
      matches(run.tick(41500.0).alerts, [due(late, 41500)])
    })
  )
  Vitest.verify(
    "Quantum names only the primary Sin Bearer when secondary rows arrive first",
    () => {
      let run = start()
      let (primary, secondary) = Input.twoTargetRows("AC86", eater, "0017")
      equal(run.log(100000.0, secondary).alerts, [])
      matches(
        run.log(100010.0, primary).alerts,
        [{"messageKey": "sinBearerOther", "values": {"player": "First Player"}}],
      )
    },
  )

  let throughFirstDrain = () => {
    let run = start()
    run.log(100.0, effect("24A", grief, grief, "23"))->ignore
    run.log(100000.0, action("AC86", eater))->ignore
    run.log(104200.0, cast("AC41", grief))->ignore
    run.log(180700.0, cast("AC61", grief))->ignore
    run
  }
  Vitest.verify(
    "Quantum warns for the second Sun and binds one short cue to the chosen route",
    () => {
      let run = throughFirstDrain()
      equal(run.tick(262899.0).alerts, [])
      matches(run.tick(262900.0).alerts, [due("towerLight", 262900)])
      run.log(263800.0, cast("AC41", grief))->ignore
      equal(run.tick(274900.0).alerts, [])
      matches(run.tick(275000.0).alerts, [due("towersThenBleed", 275000)])
    },
  )
  Vitest.verify(
    "Quantum still shows the second Sun and delivers both leads without the selector",
    () => {
      let run = throughFirstDrain()
      matches(run.tick(262900.0).alerts, [due("towerLight", 262900)])
      run.upcoming()
      ->Vitest.expect
      ->contains({"id": "drain-one/main/abyssal-sun-prediction", "remainingMs": 16000})
      matches(run.tick(274900.0).alerts, [due("towersThenBleed", 274900)])
      equal(run.tick(278900.0).alerts, [])
    },
  )
  [
    ("AC41", "ball-first", 10300.0, "blade-of-first-light-1081", 8100.0),
    ("AC49", "ball-second", 10100.0, "ball-of-fire-2101", 10100.0),
  ]->Array.forEach(((ability, route, duration, impact, impactAt)) =>
    Vitest.verify(
      "Quantum lands in the shared Spinelash schedule if " ++ ability ++ " expires",
      () => {
        let run = start()
        startFight(run)
        let at = 56500.0
        let selection = run.log(at, cast(ability, grief))
        equal(phase(selection), Some("opening/main/blade/" ++ route))
        equal(next(run, impact), Some(impactAt))
        equal(phase(run.tick(at +. duration)), Some("spinelash-one/main"))
        equal(next(run, "/burning-chains-searing-chains-3153"), Some(13100.0))
      },
    )
  )
  [true, false]->Array.forEach(started =>
    Vitest.verify(
      "Quantum recovers a missed opening branch, started=" ++ Bool.toString(started),
      () => {
        let run = start()
        if started {
          startFight(run)
        }
        let (ability, actor) = started ? ("AC5D", grief) : ("AC72", eater)
        equal(phase(run.log(100000.0, action(ability, actor))), Some("spinelash-one/main"))
        equal(next(run, "/hellish-earth-3554"), Some(started ? 38300.0 : 11000.0))
        run.log(105000.0, "Director 21:80034E6C:4000000F:B5D:00:00:00")->ignore
        equal(run.upcoming(), [])
      },
    )
  )
  Vitest.verify("Quantum reaches the next Blade choice when a middle selector is missing", () => {
    let run = start()
    run.log(100000.0, action("AC86", eater))->ignore
    run.log(126000.0, action("AC5D", grief))->ignore
    equal(phase(run.session), Some("spinelash-two/main"))
    run.log(210000.0, action("AC84", eater))->ignore
    equal(phase(run.session), Some("drain-one/main"))
    equal(phase(run.log(270000.0, cast("AC49", grief))), Some("drain-one/main/blade/ball-second"))
  })
  asyncTest(
    "Quantum keeps the action-driven combo and localizes the same advice",
    {timeout: 5000},
    async () => {
      let run = start()
      run.log(100.0, cast("AC44", grief))->ignore
      let result = run.log(200.0, cast("AC4D", eater))
      matches(
        result.alerts,
        [
          {
            "messageKey": "combo",
            "durationMs": 8000,
            "dueMs": 200,
            "values": {"first": "chains", "second": "middle"},
          },
        ],
      )
      let (en, ko) = await Promise.all2((
        ContentRuntime.createI18n("en", entry.catalogs),
        ContentRuntime.createI18n("ko", entry.catalogs),
      ))
      let values = Dict.fromArray([
        ("first", ContentRuntime.Text("chains")),
        ("second", ContentRuntime.Text("middle")),
      ])
      matches(
        ContentRuntime.translate(en, "combo", Some({values: values})),
        {"text": "AoE + Stop Moving! => Get Middle"},
      )
      matches(
        ContentRuntime.translate(ko, "combo", Some({values: values})),
        {"text": "전체 공격 + 이동 멈추기! => 중앙으로"},
      )
    },
  )
  Vitest.verify(
    "Quantum requires six distinct Scourging Blaze origins and keeps the announced corner",
    () => {
      let run = start()
      run.log(100.0, cast("AEFE", grief))->ignore
      let positions = [
        (-618.0, -288.0),
        (-618.0, -288.0),
        (-612.0, -294.0),
        (-606.0, -300.0),
        (-600.0, -306.0),
        (-588.0, -303.0),
      ]
      let listen = (at, x, y) => run.log(at, coordinates("AC53", x, y)).alerts
      equal(
        positions->Array.flatMapWithIndex(((x, y), index) =>
          listen(200.0 +. Int.toFloat(index) *. 100.0, x, y)
        ),
        [],
      )
      let values = {"frontBack": "back", "leftRight": "right"}
      matches(listen(800.0, -582.0, -291.0), [{"messageKey": "abyssalPreview", "values": values}])
      equal(listen(850.0, -600.0, -310.0), [])
      matches(
        run.log(900.0, cast("AC56", grief)).alerts,
        [{"messageKey": "abyssalDodge", "durationMs": 14000, "values": values}],
      )
    },
  )
  Vitest.verify(
    "Quantum reads the counterclockwise wrap and needs two samples on the next cast",
    () => {
      let run = start()
      let wall = (x, y, heading) =>
        "263 107:40000004:AC5A:" ++ point(x, y) ++ ":0:" ++ Float.toString(heading)
      let north = wall(-600.0, -310.0, 0.0)
      let sixth = Math.Constants.pi /. 6.0
      run.log(100.0, cast("AC59", eater))->ignore
      run.log(200.0, north)->ignore
      run.log(300.0, wall(-600.0, -290.0, 0.0))->ignore
      equal(run.log(400.0, wall(-605.0, -308.66, 0.0)).alerts, [])
      matches(
        run.log(500.0, wall(-595.0, -291.34, sixth)).alerts,
        [{"messageKey": "wallDouble", "values": {"dir1": "NNE", "dir2": "SSW", "inOut": "in"}}],
      )
      let (primary, late) = Input.twoTargetRows("AC5B", eater, "0012")
      run.log(1000.0, primary)->ignore
      run.log(1500.0, cast("AC59", eater))->ignore
      equal(run.log(1600.0, north).alerts, [])
      run.log(1650.0, late)->ignore
      // An omitted Shackles effect may arrive after the second Bounds cast.
      run.log(1660.0, action("AC72", eater))->ignore
      matches(
        run.log(1700.0, wall(-595.0, -308.66, -.sixth)).alerts,
        [{"messageKey": "wallSingle", "values": {"dir": "NNW", "inOut": "out"}}],
      )
    },
  )
}
