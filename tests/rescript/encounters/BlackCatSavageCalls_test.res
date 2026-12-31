module F = LightHeavyweightFixture
open F

@get external placements: RuleTask.state => dict<CompassGeometry.point> = "placements"

let raid = "r1s"
let verify = (title, run) => check(raid, title, run)
let cat = boss("블랙 캣")
let move = (run: Driver.driver, atMs, id, actor) => run.log(atMs, Input.cast(id, actor, None, None))
let hit = (run: Driver.driver, atMs, id, actor) => run.log(atMs, Input.action(id, actor, None))
let start = id => {
  let run = driver(raid, id, None, None)
  snapshot(run, "4CA")
  run
}
let messages = (run: Driver.driver) => run.session.sharedState->Option.map(placements)
let wipe = (run: Driver.driver, atMs) =>
  run.log(atMs, "Director 21:80000000:4000000F:00:00:00:00")->ignore

[
  ("945D", "partnerStacks", "Partner Stacks", "파트너 쉐어"),
  ("945F", "global.healerGroups", "Healer Groups", "힐러 그룹"),
]->Array.forEach(((id, key, english, korean)) =>
  checkAsync(
    raid,
    "keeps immediate and 24.4-second " ++ id ++ " reminders and cancels them on wipe",
    async () => {
      let run = start("r1s-reminder")
      partial(
        move(run, 100.0, id, cat).alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "dueMs": 100,
            "severity": "info",
            "durationMs": 3000,
          },
        ],
      )
      equal(run.tick(24499.0).alerts, [])
      partial(
        run.tick(24500.0).alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "dueMs": 24500,
            "severity": "info",
            "durationMs": 3000,
          },
        ],
      )
      let locale = await ContentRuntime.createI18n("en", entry(raid).catalogs)
      equal(translated(locale, "en", key), Some(english))
      equal(translated(locale, "ko", key), Some(korean))
      move(run, 25000.0, id, cat)->ignore
      wipe(run, 25100.0)
      equal(run.tick(49400.0).alerts, [])
      equal(run.failures, [])
    },
  )
)
verify("keeps cut-start branch clocks unknown while direct warnings remain available", () => {
  let run = start("r1s-cut-start")
  run.log(100.0, "260 104:1:1:1:1")->ignore
  hit(run, 200.0, "9463", actor("40000002", "Soulshade"))->ignore
  hit(run, 300.0, "87A2", boss("Black Cat"))->ignore
  equal(run.upcoming(), [])
  partial(
    move(run, 400.0, "9494", cat).alerts,
    [{"messageKey": "global.bigAoe", "dueMs": 400, "severity": "info"}],
  )
})
verify("identifies Pawprint by actor ID and clears it on wipe", () => {
  let run = start("r1s-pawprint")
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run.log(100.0, "TargetIcon 1B:10000002:Player:0000:0000:021A:0000:0000:0000")->ignore
  let copy = actor("40000002", "Copy Cat")
  partial(
    move(run, 200.0, "9446", copy).alerts,
    [{"messageKey": "launchOther", "dueMs": 200, "values": {"player": "Player"}}],
  )
  run.log(300.0, "TargetIcon 1B:10000001:Player:0000:0000:021A:0000:0000:0000")->ignore
  partial(move(run, 400.0, "9448", copy).alerts, [{"messageKey": "stunSelf", "dueMs": 400}])
  wipe(run, 500.0)
  equal(move(run, 600.0, "9446", copy).alerts, [])
})
let opening = () =>
  withInputs(raid, [zone(1.0, "4CA")], ()).session
  ->TimelineFixture.requireSessionFrame
  ->TimelineFixture.combat(0.0)
[
  ("cleaves-first", 318_600.0, "87A2", "Black Cat", 51_100.0),
  ("baits-first", 311_600.0, "9463", "Soulshade", 58_000.0),
]->Array.forEach(((step, atMs, id, source, duration)) =>
  verify("joins the second Mouser exactly once from " ++ step, () => {
    let selected = TimelineFixture.ability(opening(), atMs, source, id)
    equal(selected.phaseId, Some("fight/" ++ step))
    let joined = TimelineFixture.ability(selected, atMs +. duration, "Black Cat", "9494")
    equal(joined.phaseId, Some("fight/second-mouser"))
    let cueIds = joined.cues->Array.map(cue => cue.eventId)
    equal(
      cueIds->Array.filter(id => id->String.includes("/bloody-scratch-")),
      ["fight/second-mouser/bloody-scratch-5000"],
    )
    equal(
      cueIds
      ->Array.filter(id => !(id->String.startsWith("fight/second-mouser/")))
      ->Array.every(id => id->String.startsWith("fight/" ++ step ++ "/")),
      true,
    )
  })
)
verify("takes the source's default cleave route when the branch observations are missing", () => {
  let frame = TimelineFixture.advance(opening(), 318_600.0)
  equal(frame.phaseId, Some("fight/cleaves-first"))
})
verify("uses the position received during Mouser's delay", () => {
  let result = withInputs(
    raid,
    [
      zone(1.0, "4CA"),
      cast(2.0, 100.0, "996C", cat, None, None),
      F.log(3.0, 200.0, "271 10F:40000001:0:00:00:105:105:0"),
      tick(4.0, 300.0),
    ],
    (),
  )
  partial(result.session.alerts, [{"messageKey": "mouserReturn", "durationMs": 11000}])
})
[1000.0, 100000.0]->Array.forEach(atMs =>
  verify(
    "uses the stored Mouser teleport despite later movement at " ++ Float.toString(atMs) ++ " ms",
    () => {
      let run = start("r1s-placement")
      run.log(100.0, "271 10F:40000001:0:00:00:95:105:0")->ignore
      run.log(atMs -. 50.0, "261 105:Change:40000001:PosX:105:PosY:105:PosZ:0")->ignore
      move(run, atMs, "996C", cat)->ignore
      equal(run.tick(atMs +. 199.0).alerts, [])
      partial(
        run.tick(atMs +. 200.0).alerts,
        [{"messageKey": "mouserStay", "dueMs": atMs +. 200.0, "durationMs": 11000}],
      )
    },
  )
)
verify("remembers old clone teleports despite movement and only warns once per stored leap", () => {
  let north = "Tether 23:40000002:그림자 영혼:10000001:Player:0000:0000:0066:0000:0000:0000"
  let south = "Tether 23:40000003:그림자 영혼:10000001:Player:0000:0000:0066:0000:0000:0000"
  let inputs = [
    zone(1.0, "4CA"),
    F.log(2.0, 10.0, "271 10F:40000002:0:00:00:100:90:0"),
    F.log(3.0, 20.0, "271 10F:40000003:0:00:00:100:110:0"),
    F.log(4.0, 100025.0, "261 105:Change:40000002:PosX:100:PosY:110:PosZ:0"),
    cast(5.0, 100030.0, "944D", cat, None, None),
    F.log(6.0, 100040.0, north),
    cast(7.0, 100050.0, "982F", cat, None, None),
    F.log(8.0, 100060.0, south),
    F.log(9.0, 100070.0, north),
    F.log(10.0, 100080.0, south),
    F.log(11.0, 100090.0, north),
  ]
  let result = withInputs(raid, inputs, ())
  partial(
    result.alerts->Array.filter(alert => alert.messageKey->String.startsWith("clone")),
    [
      {"messageKey": "clonePawOutsideFirst", "values": {"direction": "E"}},
      {"messageKey": "cloneCrossing", "values": {"direction": "E"}},
    ],
  )
})
[
  "261 105:Remove:40000001",
  "261 105:Add:40000001:Name:Black Cat",
  "RemoveCombatant 04:40000001:Black Cat:0:64:0000:0::0:0:1:1:0:0:0:0:95:105:0:0",
  "AddCombatant 03:40000001:Black Cat:0:64:0000:0::0:0:1:1:0:0:0:0:105:105:0:0",
]->Array.forEach(lifecycle =>
  verify("drops placement and pending Mouser work on actor lifecycle: " ++ lifecycle, () => {
    let run = start("r1s-lifetime")
    run.log(100.0, "271 10F:40000001:0:00:00:95:105:0")->ignore
    move(run, 200.0, "996C", cat)->ignore
    run.log(250.0, lifecycle)->ignore
    equal(messages(run), Some(Dict.make()))
    run.log(260.0, "271 10F:40000001:0:00:00:105:105:0")->ignore
    equal(run.tick(400.0).alerts, [])
    equal(run.failures, [])
  })
)
verify("does not substitute current coordinates for an unobserved or wiped teleport", () => {
  let run = start("r1s-missing-placement")
  run.log(100.0, "261 105:Change:40000001:PosX:95:PosY:105:PosZ:0")->ignore
  move(run, 200.0, "996C", cat)->ignore
  equal(run.tick(400.0).alerts, [])
  run.log(500.0, "271 10F:40000001:0:00:00:95:105:0")->ignore
  wipe(run, 600.0)
  move(run, 700.0, "996C", cat)->ignore
  equal(run.tick(900.0).alerts, [])
  equal(messages(run), Some(Dict.make()))
})

verify(
  "keeps the original clone deadline for a repeated swipe and replaces a changed swipe",
  () => {
    let run = start("r1s-swipe-correction")
    move(run, 100.0, "945D", cat)->ignore
    move(run, 300.0, "945F", cat)->ignore
    move(run, 500.0, "945F", cat)->ignore
    equal(run.tick(24500.0).alerts, [])
    partial(run.tick(24700.0).alerts, [{"messageKey": "global.healerGroups", "dueMs": 24700.0}])
    equal(run.tick(24900.0).alerts, [])
  },
)

[
  ("944D", "W", "outsideInside"),
  ("944E", "W", "insideOutside"),
  ("944F", "E", "insideOutside"),
  ("9450", "E", "outsideInside"),
]->Array.forEach(((id, direction, key)) =>
  verify("pairs leap direction with paw order for " ++ id, () => {
    let run = start("paw-" ++ id)
    partial(
      move(run, 100.0, id, cat).alerts,
      [{"messageKey": key, "values": {"direction": direction}}],
    )
  })
)
