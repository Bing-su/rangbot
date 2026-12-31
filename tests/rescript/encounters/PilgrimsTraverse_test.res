module Input = CombatInputFixture
module Driver = EncounterDriver

let id = "dt-deep-dungeon-pilgrims-traverse"
external raw: 'value => unknown = "%identity"
external wire: 'value => Driver.fixture = "%identity"
@send external fixed: (float, @as(4) _) => string = "toFixed"
let equal = (actual, expected) => actual->Vitest.expect->Vitest.equal(expected)
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)

let registration = suffix =>
  switch EncounterRegistry.registry->Array.find(entry => entry.id == id ++ suffix) {
  | Some(entry) => entry
  | None => JsError.throwWithMessage("Missing Pilgrim's Traverse " ++ suffix)
  }

let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let playerSnapshot = job =>
  {
    "kind": "playerSnapshot",
    "elapsedMs": 0,
    "playerId": player.id,
    "playerName": player.name,
    "job": job,
  }

let driver = (floor, zone, source, language) => {
  let run = Driver.create(
    {encounter: raw(registration("-" ++ floor).encounter)},
    source,
    Some(language),
    None,
  )
  run.next(wire(Input.zone(1.0, 0.0, zone)))->ignore
  run
}
let withPlayer = (floor, zone, job) => {
  let run = driver(floor, zone, id ++ "-" ++ floor, "ko")
  run.next(wire(playerSnapshot(job)))->ignore
  run
}
let boss = (name): Input.actor => {id: "40000001", name}
let cast = (id, actor) => Input.cast(id, actor, None, None)
let longCast = (id, actor, target) => Input.cast(id, actor, target, Some({castTimeSeconds: 8.0}))
let names = (frame: SessionFrame.t) => frame.alerts->Array.map(alert => alert.messageKey)

module Shared = {
  type envelope = {sourceId: string, sequence: float}
  @val @scope("Object") external order: (dict<unit>, envelope, 'value) => unknown = "assign"

  let routes =
    EncounterRegistry.registry
    ->Array.filter(entry => entry.id->String.startsWith(id))
    ->Array.map((entry): EncounterRouter.route => {
      id: entry.id,
      encounter: raw(entry.encounter),
      zoneIds: entry.zoneIds,
    })
  let enter = (zone, language) => {
    let sourceId = "pilgrims-traverse"
    let state = ref(EncounterRouter.create(routes, sourceId, Some({logLanguage: language})))
    let send = input => {
      let sequence = state.contents.session.sequence->Option.getOr(0.0) +. 1.0
      let envelope = {sourceId, sequence}
      let result = EncounterRouter.router.step(state.contents, order(Dict.make(), envelope, input))
      state := result.state
      result.state.session
    }
    send(raw(Input.zone(1.0, 0.0, zone)))->ignore
    let log = (elapsedMs, line) =>
      send(
        raw({
          "kind": "log",
          "elapsedMs": elapsedMs,
          "imported": false,
          "line": Input.log(0.0, elapsedMs, line).line,
        }),
      )
    (send, log)
  }

  [
    ("501", "1C36", "24", "haste"),
    ("505", "23F8", "05", "poisonfruit"),
    ("50A", "282F", "05", "barkbalm"),
    ("50A", "282F", "09", "unknown"),
  ]->Array.forEach(((zone, code, param, item)) =>
    Vitest.verify(
      "Pilgrim's Traverse reads duplicate " ++
      item ++
      " from " ++
      code ++
      "/" ++
      param ++
      " in " ++
      zone,
      () => {
        let (_, log) = enter(zone, "en")
        matches(
          log(100.0, "SystemLogMessage 29:80000001:" ++ code ++ ":0:" ++ param ++ ":0").alerts,
          [
            {
              "messageKey": "duplicateItem",
              "values": {"item": item},
              "severity": "info",
              "dueMs": 100,
            },
          ],
        )
        matches(
          log(200.0, "SystemLogMessage 29:80000001:1C4D:0:0:0").alerts,
          [{"messageKey": "pylonActive", "dueMs": 200}],
        )
      },
    )
  )
  [(21, ["interruptMimic"]), (24, [])]->Array.forEach(((job, expected)) =>
    Vitest.verify(
      "Pilgrim's Traverse uses the interrupt capability of job " ++
      Int.toString(job) ++ " on Korean Mimic casts",
      () => {
        let (send, log) = enter("504", "ko")
        send(raw(playerSnapshot(job)))->ignore
        equal(names(log(100.0, cast("AF34", boss("미믹")))), expected)
      },
    )
  )
  @module("vite-plus/test")
  external testAsync: (string, Vitest.options, unit => promise<unit>) => unit = "it"
  [("en", "Poisonfruit duplicate"), ("ko", "숙명 중복")]->Array.forEach(((
    language,
    expected,
  )) =>
    testAsync(
      "Pilgrim's Traverse localizes duplicate incense in " ++ language,
      {timeout: 5000},
      async () => {
        let translator = await ContentRuntime.createI18n(language, registration("").catalogs)
        let values = Dict.fromArray([("item", ContentRuntime.Text("poisonfruit"))])
        switch ContentRuntime.translate(translator, "duplicateItem", Some({values: values})) {
        | Translated({text}) => equal(text, expected)
        | Missing(_) => JsError.throwWithMessage("Missing duplicate incense translation")
        }
      },
    )
  )
  Vitest.verify(
    "Pilgrim's Traverse dispatches shared and floor-specific rules through live routing",
    () => {
      let (_, log) = enter("504", "ko")
      matches(
        log(100.0, "SystemLogMessage 29:80000001:1C4D:0:0:0").alerts,
        [{"contentId": id, "messageKey": "pylonActive"}],
      )
      matches(
        log(200.0, cast("A48B", boss("면죄된 순진"))).alerts,
        [{"contentId": id ++ "-31-40", "messageKey": "knockbacks", "durationMs": 18000}],
      )
    },
  )
}

module EarlyFloors = {
  Vitest.verify(
    "Pilgrim's Traverse finds the wide Hedge Mazing safe spot after distinct casts",
    () => {
      let run = driver("01-10", "501", "ornamental-leafman", "ko")
      let north = "263 107:40000002:AF37:-300:-310:0:0"
      let south = "263 107:40000003:AF37:-300:-290:0:0"
      let northwest = "263 107:40000004:AF37:-310:-310:0:0"
      matches(
        [
          run.log(100.0, north).alerts,
          run.log(150.0, north).alerts,
          run.log(200.0, south).alerts,
          run.log(300.0, northwest).alerts,
        ],
        [
          [],
          [],
          [],
          [
            {
              "messageKey": "hedgeSafe",
              "values": {"safe": "E"},
              "severity": "info",
              "durationMs": 13200,
            },
          ],
        ],
      )
      run.log(14000.0, Input.action("AF36", boss("꽃인간"), None))->ignore
      matches(
        [
          run.log(14100.0, north).alerts,
          run.log(14200.0, south).alerts,
          run.log(14300.0, northwest).alerts,
        ],
        [[], [], [{"messageKey": "hedgeSafe", "dueMs": 14300}]],
      )
    },
  )
  Vitest.verify("Pilgrim's Traverse warns five seconds before Leafmash", () => {
    let run = driver("01-10", "501", "ornamental-leafman", "en")
    run.log(
      100.0,
      "StartsCasting 14:40000001:Ornamental Leafman:AC17:Leafmash:E0000000::8.00:0:0:0:0",
    )->ignore
    equal(run.tick(3099.0).alerts, [])
    matches(run.tick(3100.0).alerts, [{"messageKey": "awayFromJumps", "dueMs": 3100}])
  })
  Vitest.verify(
    "Pilgrim's Traverse reads distinct Korean foot telegraphs and clears them on landing",
    () => {
      let run = driver("11-20", "502", "forgiven-emulation", "ko")
      let actor = boss("면죄된 모방")
      let foot = (time, count) =>
        run.log(time, Input.gain("808", actor, actor, Some(count), None)).alerts
      matches(
        [
          foot(100.0, "395"),
          foot(101.0, "395"),
          foot(200.0, "398"),
          foot(250.0, "399"),
          foot(300.0, "397"),
          foot(400.0, "396"),
        ],
        [
          [],
          [],
          [],
          [],
          [],
          [{"messageKey": "touchdown", "values": {"first": "NE", "last": "NW"}, "dueMs": 400}],
        ],
      )
      run.log(500.0, Input.action("A9BF", actor, None))->ignore
      matches(
        [foot(600.0, "396"), foot(700.0, "397"), foot(800.0, "398"), foot(900.0, "395")],
        [
          [],
          [],
          [],
          [{"messageKey": "touchdown", "values": {"first": "NW", "last": "NE"}, "dueMs": 900}],
        ],
      )
    },
  )
  let enemy = boss("면죄된 배반")
  [
    ("9ADA", "middleOrOuter"),
    ("9ADB", "innerOrOuter"),
    ("9AFA", "innerOrMiddle"),
    ("9B3F", "innerOrMiddle"),
  ]->Array.forEach(((ability, safe)) =>
    Vitest.verify("Pilgrim's Traverse warns four seconds before Brutal Halo " ++ ability, () => {
      let run = driver("21-30", "503", "forgiven-treachery", "ko")
      run.log(100.0, longCast(ability, enemy, None))->ignore
      equal(run.tick(4099.0).alerts, [])
      matches(
        run.tick(4100.0).alerts,
        [{"messageKey": safe, "dueMs": 4100, "durationMs": 4000, "countdownMs": 4000}],
      )
    })
  )
  [
    ("9E67", "global.goLeft", "rightBehindHand"),
    ("AF7F", "global.goRight", "leftBehindHand"),
  ]->Array.forEach(((ability, first, next)) =>
    Vitest.verify(
      "Pilgrim's Traverse switches sides on the observed Grip of Salvation " ++ ability,
      () => {
        let run = driver("21-30", "503", "forgiven-treachery", "ko")
        matches(
          run.log(100.0, cast(ability, enemy)).alerts,
          [{"messageKey": first, "dueMs": 100, "durationMs": 1500}],
        )
        let (primary, secondary) = Input.twoTargetRows(ability, enemy, "0012")
        matches(
          run.log(1500.0, secondary),
          {
            "contentFailures": [],
            "alerts": [{"messageKey": next, "dueMs": 1500, "durationMs": 8000}],
          },
        )
        equal(run.log(1510.0, primary).alerts, [])
      },
    )
  )
}

module MiddleFloors = {
  [
    ("31-40", "504", "순례길 석병", "9E6D", "global.outOfMelee"),
    ("41-50", "505", "오그부나발리", "AA12", "standInQuicksand"),
  ]->Array.forEach(((floor, zone, actor, ability, message)) =>
    Vitest.verify(
      "Pilgrim's Traverse " ++ floor ++ " warns three seconds before cast " ++ ability,
      () => {
        let run = withPlayer(floor, zone, 24)
        run.log(100.0, longCast(ability, boss(actor), None))->ignore
        equal(run.tick(5099.0).alerts, [])
        matches(run.tick(5100.0).alerts, [{"messageKey": message, "dueMs": 5100}])
      },
    )
  )
  [(21, ["global.interruptTarget"]), (22, ["global.stunTarget"]), (24, [])]->Array.forEach(((
    job,
    expected,
  )) =>
    Vitest.verify(
      "Pilgrim's Traverse prioritizes interruption then stun for job " ++ Int.toString(job),
      () => {
        let run = withPlayer("41-50", "505", job)
        let frame = run.log(100.0, cast("A37A", boss("순례길 아나콘다")))
        equal(names(frame), expected)
        equal(frame.contentFailures, [])
      },
    )
  )
  Vitest.verify("Pilgrim's Traverse keeps the Smoldering Scales lead and countdown", () => {
    let run = withPlayer("51-60", "506", 24)
    let monitor = boss("순례길 감시도마뱀")
    run.log(100.0, longCast("A4E4", monitor, Some(monitor)))->ignore
    equal(run.tick(7099.0).alerts, [])
    matches(
      run.tick(7100.0).alerts,
      [
        {
          "messageKey": "stopAttackingTarget",
          "values": {"target": monitor.name},
          "dueMs": 7100,
          "durationMs": 7000,
          "countdownMs": 7000,
        },
      ],
    )
  })

  let swipe = angle => "263 107:40000002:A9AD:0:0:0:" ++ fixed(angle)
  let pi = Math.Constants.pi
  [
    (pi, "swipeRewind", Dict.fromArray([("first", "front"), ("fourth", "left")])),
    (
      0.0,
      "swipeRepeat",
      Dict.fromArray([
        ("first", "front"),
        ("fourth", "left"),
        ("fifth", "right"),
        ("eighth", "back"),
      ]),
    ),
  ]->Array.forEach(((heading, messageKey, values)) =>
    Vitest.verify("Pilgrim's Traverse follows the last telegraph for " ++ messageKey, () => {
      let run = driver("61-70", "507", "forgiven-zeal", "ko")
      let headings = [pi, 0.0, pi /. 2.0, -.pi /. 2.0, pi /. 2.0, pi, -.pi /. 2.0]
      let signals = (initial, angles) =>
        angles->Array.flatMapWithIndex(
          (angle, index) => run.log(initial +. Int.toFloat(index) *. 100.0, swipe(angle)).alerts,
        )
      equal(signals(100.0, headings), [])
      matches(
        run.log(800.0, swipe(heading)).alerts,
        [{"messageKey": messageKey, "values": values, "dueMs": 800, "durationMs": 18000}],
      )
      let (primary, late) = Input.twoTargetRows("A9A9", boss("면죄된 열의"), "0020")
      run.log(1000.0, primary)->ignore
      equal(signals(1200.0, headings), [])
      run.log(1850.0, late)->ignore
      matches(
        run.log(1900.0, swipe(heading)).alerts,
        [{"messageKey": messageKey, "values": values, "dueMs": 1900}],
      )
    })
  )
}

module UpperFloors = {
  [
    ("A9C9", "ring", "front", "back"),
    ("A9CB", "ring", "back", "front"),
    ("A9CD", "lair", "front", "back"),
    ("A9CF", "lair", "back", "front"),
  ]->Array.forEach(((ability, key, inverted, normal)) =>
    Vitest.verify(
      "Pilgrim's Traverse inverts the player's next cleave " ++ ability ++ " under Shadow of Death",
      () => {
        let run = withPlayer("71-80", "508", 24)
        let actor = boss("면죄된 모독")
        let line = cast(ability, actor)
        run.log(100.0, Input.gain("11A6", actor, player, None, None))->ignore
        matches(run.log(200.0, line).alerts, [{"messageKey": key, "values": {"side": inverted}}])
        run.log(300.0, Input.gain("11A6", actor, other, None, None))->ignore
        matches(run.log(400.0, line).alerts, [{"messageKey": key, "values": {"side": normal}}])
        run.log(500.0, Input.gain("11A6", actor, player, None, None))->ignore
        run.log(600.0, Input.gain("11A7", actor, player, None, None))->ignore
        matches(run.log(700.0, line).alerts, [{"messageKey": key, "values": {"side": normal}}])
        run.log(800.0, Input.gain("11A6", other, player, None, None))->ignore
        matches(run.log(900.0, line).alerts, [{"messageKey": key, "values": {"side": inverted}}])
      },
    )
  )
  Vitest.verify(
    "Pilgrim's Traverse warns the Pyretic target and uses the observed countdown",
    () => {
      let run = withPlayer("81-90", "509", 24)
      let succubus = boss("부름받은 서큐버스")
      matches(
        run.log(100.0, Input.cast("A93A", succubus, Some(player), None)).alerts,
        [{"messageKey": "heatOnYou", "severity": "alarm", "dueMs": 100}],
      )
      equal(run.log(200.0, Input.gain("3C0", succubus, other, Some("00"), Some(3.0))).alerts, [])
      matches(
        run.log(300.0, Input.gain("3C0", succubus, player, Some("00"), Some(3.0))).alerts,
        [
          {
            "messageKey": "stopEverything",
            "severity": "alarm",
            "dueMs": 300,
            "durationMs": 3000,
            "countdownMs": 3000,
          },
        ],
      )
    },
  )
  Vitest.verify("Pilgrim's Traverse requests line of sight only for the Arachne Web target", () => {
    let run = withPlayer("91-100", "50A", 24)
    let bachelor = boss("부름받은 총각거미")
    equal(run.log(100.0, Input.cast("AD41", bachelor, Some(other), None)).alerts, [])
    matches(
      run.log(200.0, Input.cast("AD41", bachelor, Some(player), None)).alerts,
      [
        {
          "messageKey": "global.breakLineOfSight",
          "values": {"target": bachelor.name},
          "dueMs": 200,
        },
      ],
    )
  })
}
