open EncounterTimelineScenario
let registration = registration("dt-trial-enuo-ex")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Enuo"}
let shadow: Input.actor = {id: "40000010", name: "Looming Shadow"}
let add: Input.actor = {id: "40000011", name: "Soothing Shadow"}
let player: Input.actor = {id: "10000001", name: "Player"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~options=dict{}, ~language="en", ()) => {
  let run = createDriver(entry, "enuo-ex", Some(language), Some(options))
  run.next(Driver.wire(Input.zone(1.0, 0.0, "552")))->ignore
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
let mapEffect = (flags, ~location="01", ()) => {
  `257 101:800375A9:${flags}:${Driver.text(location)}:00:0000`
}
let cardinalPoses = [(100.0, 90.0), (110.0, 100.0), (100.0, 110.0), (90.0, 100.0)]
let extra = (id, actorId, (x, y), ~heading=CompassGeometry.pi, ()) => {
  `263 107:${actorId}:${id}:${Driver.text(x)}:${Driver.text(y)}:0:${Driver.text(heading)}`
}
let marker = (markerId, targetId) => {
  `TargetIcon 1B:${targetId}:Target:0000:0000:${markerId}:0000:0000:0000`
}
check("enuo-ex", "realigns tower casts and exits the beacon repeat at the portal break", () => {
  let run = driver()
  run.log(100.0, "260 104:0:0:1:0")->ignore
  run.log(200.0, "260 104:0:1:0:1")->ignore
  run.log(177100.0, Input.cast("C35D", add, None, None))->ignore
  run.log(222000.0, Input.cast("C35D", add, None, None))->ignore
  equal(remaining(run, "/empty-shadow-1839"), Some(7000.0))
  equal(
    timelineFrame(run.log(230000.0, mapEffect("00200010", ())))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/beacon"),
  )
  equal(
    timelineFrame(run.tick(232500.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("fight/beacon-repeat"),
  )
  run.log(246500.0, Input.action("C361", add, None))->ignore
  equal(remaining(run, "/nothingness-3055"), Some(3000.0))
  equal(
    timelineFrame(run.log(260000.0, mapEffect("02000100", ())))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/portal"),
  )
  equal(
    timelineFrame(run.tick(281700.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("fight/second"),
  )
})

check("enuo-ex", "recovers directly on the Lightless World impact and wipes", () => {
  let run = driver(~options=dict{}, ~language="ko", ())
  let koBoss: Input.actor = {...boss, name: "에누오"}
  equal(
    timelineFrame(run.log(1000.0, Input.action("C36F", koBoss, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/second"),
  )
  equal(remaining(run, "/almagest-5197"), Some(11800.0))
  equal(
    timelineFrame(run.log(2000.0, wipe))->Option.flatMap(frame => frame.TimelineState.phaseId),
    None,
  )
  equal(
    timelineFrame(run.log(3000.0, Input.action("C37E", koBoss, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/second"),
  )
})

let darkOrbs = (run: Driver.driver) => {
  cardinalPoses->Array.forEachWithIndex(((x, y), ordinal) => {
    let index = Int.toFloat(ordinal)
    let id = "4000002" ++ Driver.text(index)
    run.log(
      310.0 +. index *. 10.0,
      `AddCombatant 03:${Driver.text(id)}:Orb:00:64:0000:00::14095:18701:1:1:0:0:0:0:${Driver.text(
          x,
        )}:${Driver.text(y)}:0:0`,
    )->ignore
  })
  [0.0, 0.0, 1.0, 2.0, 3.0]->Array.forEach(index => {
    let id = "4000002" ++ Driver.text(index)
    let at = 410.0 +. index *. 10.0
    run.log(
      at,
      `Tether 23:${Driver.text(id)}:Orb:${Driver.text(player.id)}:${Driver.text(
          player.name,
        )}:0000:0000:0196:0000:0000:0000`,
    )->ignore
  })
}
[
  ("tank", "tankOrbs", someObject({"direction": "NNE"})),
  ("1", "orbSoaks", someObject({"light": "NE", "dark": "N"})),
  ("2", "orbSoaks", someObject({"light": "SE", "dark": "E"})),
  ("3", "orbSoaks", someObject({"light": "SW", "dark": "S"})),
  ("4", "orbSoaks", someObject({"light": "NW", "dark": "W"})),
]->Array.forEach(((strategy, messageKey, values)) =>
  check(
    "enuo-ex",
    `selects the ${strategy} orb priority after four distinct dark positions`,
    () => {
      let run = driver(~options=dict{"dt-trial-enuo-ex.gazeOrbStrat": strategy}, ())
      run.log(100.0, extra("C355", boss.id, (100.0, 100.0), ()))->ignore
      equal(run.tick(299.0).alerts, [])
      partial(run.tick(300.0).alerts, [{"messageKey": "gazePath", "dueMs": 300.0}])
      darkOrbs(run)->ignore
      partial(
        run.alerts->Array.filter(alert => alert.messageKey != "gazePath"),
        [{"messageKey": messageKey, "values": values, "dueMs": 440.0}],
      )
    },
  )
)

[
  ("1", true, "aimConeAt", "ENE"),
  ("2", false, "soakTowerAt", "ESE"),
  ("3", true, "aimConeAt", "WSW"),
  ("4", false, "soakTowerAt", "WNW"),
]->Array.forEach(((strategy, personal, messageKey, direction)) =>
  check(
    "enuo-ex",
    `assigns the ${strategy} intercardinal slot with personal cone=${Driver.text(personal)}`,
    () => {
      let run = driver(~options=dict{"dt-trial-enuo-ex.addPhaseStrat": strategy}, ())
      cardinalPoses->Array.forEachWithIndex(
        (pose, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(100.0 +. index, extra("C35D", "4000002" ++ Driver.text(index), pose, ()))->ignore
        },
      )
      run.log(200.0, Input.cast("C374", shadow, None, None))->ignore
      [
        "10000002",
        "10000003",
        "10000004",
        personal ? player.id : "10000005",
      ]->Array.forEachWithIndex(
        (id, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(210.0 +. index, marker("02D1", id))->ignore
        },
      )
      equal(run.tick(299.0).alerts, [])
      partial(
        run.tick(300.0).alerts,
        [{"messageKey": messageKey, "values": {"direction": direction}, "dueMs": 300.0}],
      )
    },
  )
)

check("enuo-ex", "uses the known cone assignment when tower positions are missing", () => {
  let run = driver(~options=dict{"dt-trial-enuo-ex.addPhaseStrat": "3"}, ())
  run.log(100.0, marker("02D1", player.id))->ignore
  run.log(200.0, Input.cast("C374", shadow, None, None))->ignore
  partial(run.tick(300.0).alerts, [{"messageKey": "coneOnYou"}])
  run.log(400.0, Input.cast("C374", shadow, None, None))->ignore
  equal(run.tick(500.0).alerts, [])
})

checkAsync(
  "enuo-ex",
  "resolves the under-boss portal pattern and stack variant at the original deadline",
  async () => {
    let run = driver()
    run.log(100.0, marker("02BD", player.id))->ignore
    run.log(200.0, extra("C33C", boss.id, (100.0, 100.0), ()))->ignore
    run.log(300.0, extra("C339", shadow.id, (100.0, 90.0), ()))->ignore
    equal(run.tick(699.0).alerts, [])
    let alert = at(run.tick(700.0).alerts, 0)
    partial(alert, {"messageKey": "underBoss", "durationMs": 6000.0, "dueMs": 700.0})
    let (en, ko) = await Promise.all2((
      ContentRuntime.createI18n("en", entry.catalogs),
      ContentRuntime.createI18n("ko", entry.catalogs),
    ))
    let options: ContentRuntime.messageOptions = {values: ?renderValues(alert)}
    equal(
      translatedMessage(en, "underBoss", Some(options)),
      Some("Under Boss + Away from N + Healer Groups"),
    )
    equal(
      translatedMessage(ko, "underBoss", Some(options)),
      Some("보스 아래 + 북 멀어지기 + 힐러 그룹"),
    )
  },
)

[
  (["C341", "C341"], "intercardinalSafe"),
  (["C342", "C343", "C342", "C343"], "getMiddle"),
  (["C341", "C342", "C343"], "passageSafe"),
]->Array.forEach(((abilities, messageKey)) =>
  check(
    "enuo-ex",
    `waits for the complete Passage of Naught pattern ${Driver.text(abilities)}`,
    () => {
      let run = driver()
      abilities->Array.forEachWithIndex(
        (id, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(
            100.0 +. index,
            extra(id, "4000002" ++ Driver.text(index), (100.0, 90.0), ()),
          )->ignore
        },
      )
      partial(
        run.alerts,
        [{"messageKey": messageKey, "dueMs": 100.0 +. Int.toFloat(abilities->Array.length) -. 1.0}],
      )
    },
  )
)

check(
  "enuo-ex",
  "starts the pyretic countdown on impact and suppresses duplicate action packets",
  () => {
    let run = driver()
    partial(
      run.log(100.0, Input.cast("C378", boss, None, None)).alerts,
      [{"messageKey": "meltdown", "dueMs": 100.0}],
    )
    let impact = Input.action("C378", boss, None)
    partial(
      run.log(200.0, impact->String.replaceRegExp(/^21\|/, "22|")).alerts,
      [
        {
          "messageKey": "stopThenSpread",
          "dueMs": 200.0,
          "countdownMs": 2000.0,
          "durationMs": 5000.0,
        },
      ],
    )
    equal(run.log(300.0, impact).alerts, [])
  },
)

check(
  "enuo-ex",
  "starts the next Passage volley without a partial volley from the previous cast",
  () => {
    let run = driver()
    run.log(1000.0, extra("C341", "40000010", (100.0, 90.0), ()))->ignore
    ["C342", "C343", "C342", "C343"]->Array.forEachWithIndex((ability, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(
        12300.0 +. index *. 20.0,
        extra(ability, "4000002" ++ Driver.text(index), (100.0, 90.0), ()),
      )->ignore
    })
    partial(run.alerts, [{"messageKey": "getMiddle", "dueMs": 12360.0}])
  },
)

check("enuo-ex", "Deep Freeze needs two distinct players at the first deadline", () => {
  let run = driver()
  let flare = target => Input.cast("C37C", boss, Some(target), None)
  let partner: Input.actor = {id: "10000002", name: "Partner"}
  run.log(100.0, flare(player))->ignore
  run.log(110.0, flare(boss))->ignore
  equal(run.tick(200.0).alerts, [])
  run.log(1000.0, flare(player))->ignore
  run.log(1010.0, flare(partner))->ignore
  run.log(1020.0, flare({id: "10000003", name: "Third"}))->ignore
  partial(run.tick(1100.0).alerts, [{"messageKey": "tankFlareKeepMoving"}])
  run.log(2000.0, flare(partner))->ignore
  run.log(2010.0, flare(partner))->ignore
  run.log(2099.0, flare(player))->ignore
  partial(run.tick(2100.0).alerts, [{"messageKey": "tankFlareKeepMoving"}])
})

check(
  "enuo-ex",
  "Deep Freeze resolves identity at delivery and forgets an unknown assignment",
  () => {
    let run = createDriver(entry, "enuo-ex", None, None)
    run.next(Driver.wire(Input.zone(1.0, 0.0, "552")))->ignore
    let flare = id => Input.cast("C37C", boss, Some({id, name: "Target"}), None)
    run.log(100.0, flare(player.id))->ignore
    run.log(110.0, flare("10000002"))->ignore
    equal(run.tick(200.0).alerts, [])
    run.log(300.0, flare("10000002"))->ignore
    run.log(310.0, flare("10000003"))->ignore
    run.log(350.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    partial(run.tick(400.0).alerts, [{"messageKey": "awayFromFlaresKeepMoving"}])
  },
)
