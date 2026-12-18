open EncounterTimelineScenario
type cropWisp = {id: string, name: string, count: string}
let registration = registration("dt-trial-necron-ex")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Necron"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~job=JobIds.jobIds.whm->Int.toFloat, ~language="en", ()) => {
  let run = createDriver(entry, "necron-ex", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "510")))->ignore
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
let marker = (id, ~target=boss, ~data0="0000", ()) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:${Driver.text(data0)}:0000:0000`
}
let soloAdd = baseId => {
  `AddCombatant 03:400000AB:Icy Hands:00:64:0000:00::14095:${baseId}:1:1:0:0:0:0:100:100:0:0`
}
let position = (id, x, y) => {
  `271 10F:${id}:0:00:00:${Driver.text(x)}:${Driver.text(y)}:0`
}
let tether = id => {
  `Tether 23:${id}:Hand:${Driver.text(player.id)}:${Driver.text(
      player.name,
    )}:0000:0000:0066:0000:0000:0000`
}
let action = (abilityId, ~target=player, ()) => {
  let fields = Input.action(abilityId, boss, None)->String.split("|")
  fields->Array.setUnsafe(0, "22")
  fields->Array.setUnsafe(6, target.id)
  fields->Array.setUnsafe(7, target.name)
  fields->Array.join("|")
}
[
  ("18701", "dps", "choking-grasp-4055", 5500.0),
  ("18702", "healer", "necrotic-pulse-6055", 5500.0),
  ("18703", "tank", "spreading-fear-8102", 10200.0),
]->Array.forEach(((baseId, role, first, at)) =>
  check("necron-ex", `selects the ${baseId} solo clock and rejoins the specter schedule`, () => {
    let run = driver()
    run.log(100.0, "260 104:0:0:1:0")->ignore
    equal(
      timelineFrame(run.log(200.0, "260 104:0:1:0:1"))->Option.flatMap(
        frame => frame.TimelineState.phaseId,
      ),
      Some("fight/opening"),
    )
    equal(
      timelineFrame(run.log(270700.0, soloAdd(baseId)))->Option.flatMap(
        frame => frame.TimelineState.phaseId,
      ),
      Some("fight/solo-" ++ role),
    )
    equal(remaining(run, "/" ++ first), Some(at))
    equal(
      timelineFrame(run.log(322000.0, Input.cast("AE3E", boss, None, None)))->Option.flatMap(
        frame => frame.TimelineState.phaseId,
      ),
      Some("fight/specters"),
    )
    equal(remaining(run, "/specter-of-death-10050"), Some(5000.0))
  })
)

check("necron-ex", "recovers the stopped timeline on unique actions in Korean and wipes", () => {
  let run = driver(~job=JobIds.jobIds.whm->Int.toFloat, ~language="ko", ())
  let necron: Input.actor = {...boss, name: "영원한 어둠"}
  equal(
    timelineFrame(run.log(100.0, Input.action("AE24", necron, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/opening"),
  )
  equal(remaining(run, "/inevitability-2608"), Some(10100.0))
  equal(
    timelineFrame(run.log(200.0, wipe))->Option.flatMap(frame => frame.TimelineState.phaseId),
    None,
  )
  equal(
    timelineFrame(run.log(300.0, Input.cast("AE3E", necron, None, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    None,
  )
  equal(
    timelineFrame(run.log(400.0, Input.action("AE33", necron, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/specters"),
  )
  equal(remaining(run, "/memento-mori-11382"), Some(7100.0))
})

check(
  "necron-ex",
  "reads the personal Blue Shockwave target from data0 and warns other tanks",
  () => {
    let healer = driver()
    equal(healer.log(100.0, marker("0267", ~target=boss, ~data0=other.id, ())).alerts, [])
    partial(
      healer.log(200.0, marker("0267", ~target=boss, ~data0=player.id, ())).alerts,
      [{"messageKey": "global.tankBuster", "severity": "info"}],
    )
    equal(
      driver(~job=JobIds.jobIds.pld->Int.toFloat, ()).log(
        100.0,
        marker("0267", ~target=boss, ~data0=other.id, ()),
      ).alerts->Array.length,
      1,
    )
  },
)

check(
  "necron-ex",
  "keeps cast-relative baiting and personal tower reminders on area effects",
  () => {
    let run = driver()
    let cast = Input.cast("AE06", boss, None, None)->String.replace(":1.50:", ":5.00:")
    partial(run.log(100.0, cast).alerts, [{"messageKey": "global.aoe", "dueMs": 100.0}])
    equal(run.tick(3099.0).alerts, [])
    partial(run.tick(3100.0).alerts, [{"messageKey": "baitHand", "dueMs": 3100.0}])
    run.log(4000.0, action("AF13", ~target=other, ()))->ignore
    run.log(4100.0, action("AF13", ()))->ignore
    equal(run.tick(8099.0).alerts, [])
    partial(run.tick(8100.0).alerts, [{"messageKey": "soakNextTower", "dueMs": 8100.0}])
  },
)

check("necron-ex", "keeps the last Grand Cross bait on the first hit's 26.5-second clock", () => {
  let run = driver()
  partial(run.log(100.0, action("AE18", ())).alerts, [{"messageKey": "global.baitPuddles"}])
  equal(run.log(101.0, action("AE18", ~target=other, ())).alerts, [])
  equal(run.tick(26599.0).alerts, [])
  partial(run.tick(26600.0).alerts, [{"messageKey": "baitThenIntercards", "dueMs": 26600.0}])
})

check(
  "necron-ex",
  "uses delayed hand observations for the first Specter and Circle of Lives",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("AE3E", boss, None, None))->ignore
    run.log(110.0, tether("40000010"))->ignore
    run.log(120.0, tether("40000011"))->ignore
    run.log(130.0, position("40000010", 100.0, 90.0))->ignore
    run.log(140.0, position("40000011", 100.0, 110.0))->ignore
    equal(run.tick(1099.0).alerts, [])
    partial(
      run.tick(1100.0).alerts,
      [{"messageKey": "specterSpread", "dueMs": 1100.0, "values": {"row": "middle"}}],
    )
    run.log(1200.0, Input.cast("AE38", boss, None, None))->ignore
    run.log(1300.0, position(boss.id, 90.0, 90.0))->ignore
    equal(run.tick(1399.0).alerts, [])
    partial(
      run.tick(1400.0).alerts,
      [{"messageKey": "circle.NW", "dueMs": 1400.0, "durationMs": 6500.0}],
    )
  },
)

check(
  "necron-ex",
  "keeps the source's two different hand timings for the second and third circles",
  () => {
    let run = driver()
    run.log(100.0, tether("40000010"))->ignore
    run.log(110.0, position("40000010", 100.0, 90.0))->ignore
    run.log(200.0, position(boss.id, 90.0, 90.0))->ignore
    run.log(1000.0, Input.cast("AE38", boss, None, None))->ignore
    run.tick(1200.0)->ignore
    run.log(2000.0, Input.cast("AE38", boss, None, None))->ignore
    partial(
      run.tick(2200.0).alerts,
      [{"messageKey": "circleThenDodge", "values": {"direction": "NW"}}],
    )
    run.log(3000.0, Input.cast("AE38", boss, None, None))->ignore
    partial(
      run.tick(3200.0).alerts,
      [{"messageKey": "waitThenCircle", "values": {"direction": "NW"}}],
    )
  },
)

let wisps = ["3B8", "3B9", "3BA", "3BB"]->Array.mapWithIndex((count, index): cropWisp => {
  count,
  id: "4000002" ++ Int.toString(index),
  name: "Azure Aether",
})
let cropEvidence = (run: Driver.driver) => {
  ["025C", "025D", "025E", "025F"]->Array.forEachWithIndex((id, ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(100.0 +. index, marker(id, ()))->ignore
  })
  wisps->Array.forEachWithIndex((wisp, ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(
      200.0 +. index,
      Input.gain("808", boss, {id: wisp.id, name: wisp.name}, Some(wisp.count), None),
    )->ignore
  })
  run.request(None)
}
let cropReply = (heights, sampledAtMs) => {
  PositionQuery.Positions({
    positions: wisps->Array.mapWithIndex(({id}, index): PositionQueryFields.sample => {
      let z = heights->Array.get(index)->Option.flatMap(height => height)
      {actorId: id, x: 100.0, y: 100.0, sampledAtMs, ?z}
    }),
  })
}
checkAsync(
  "necron-ex",
  "rotates the four recorded reaping directions from a fresh height sample",
  async () => {
    let run = driver()
    let request = cropEvidence(run)
    partial(request, {"actorIds": wisps->Array.map(({id}) => id)})
    equal(
      run.reply(
        210.0,
        request,
        cropReply([Some(10.0), Some(10.0), Some(0.0), Some(10.0)], 210.0),
      ).alerts,
      [],
    )
    let alert = at(run.log(300.0, Input.cast("B06F", boss, None, None)).alerts, 0)
    partial(alert, {"messageKey": "cropOrder", "dueMs": 300.0, "durationMs": 18000.0})
    let (english, korean) = await Promise.all2((
      ContentRuntime.createI18n("en", entry.catalogs),
      ContentRuntime.createI18n("ko", entry.catalogs),
    ))
    let options: ContentRuntime.messageOptions = {values: ?renderValues(alert)}
    equal(
      translatedMessage(english, "cropOrder", Some(options)),
      Some("Middle => Sides => Out => In + Healer Groups"),
    )
    equal(
      translatedMessage(korean, "cropOrder", Some(options)),
      Some("중앙 => 양옆으로 => 밖으로 => 안으로 + 힐러 그룹"),
    )
  },
)

[
  [Some(10.0), Some(10.0), Some(0.0), None],
  [Some(10.0), Some(10.0), Some(0.0), Some(3.0)],
  [Some(10.0), Some(10.0), Some(10.0), Some(10.0)],
]->Array.forEach(heights =>
  check(
    "necron-ex",
    `keeps the crop sequence unresolved with heights ${Driver.text(heights)}`,
    () => {
      let run = driver()
      let request = cropEvidence(run)
      equal(run.reply(210.0, request, cropReply(heights, 210.0)).alerts, [])
      equal(run.log(300.0, Input.cast("B070", boss, None, None)).alerts, [])
    },
  )
)

check(
  "necron-ex",
  "keeps the hand instruction on the seventh circle after Mass Macabre recovery",
  () => {
    let run = driver()
    let sphere: Input.actor = {id: "40000020", name: "Sphere"}
    run.log(1000.0, Input.action("AE33", boss, None))->ignore
    run.log(1100.0, position("40000010", 100.0, 90.0))->ignore
    run.log(1150.0, position(sphere.id, 110.0, 90.0))->ignore
    run.log(1200.0, tether("40000010"))->ignore
    run.log(1300.0, Input.cast("AE3E", boss, None, None))->ignore
    run.tick(2300.0)->ignore
    run.log(2500.0, Input.cast("AE38", sphere, None, None))->ignore
    partial(run.tick(2700.0).alerts, [{"messageKey": "circle.NE"}])
    run.log(4500.0, Input.cast("AE38", sphere, None, None))->ignore
    partial(
      run.tick(4700.0).alerts,
      [{"messageKey": "circleLean", "values": {"direction": "NE", "toward": "middle"}}],
    )
  },
)

let cross = id => marker("0263", ~target={id, name: "Marked"}, ())

check("necron-ex", "does not mix an incomplete Grand Cross with the next spread", () => {
  let run = driver()
  [player.id, other.id, "10000003"]->Array.forEach(id =>
    equal(run.log(100.0, cross(id)).alerts, [])
  )
  run.log(200.0, action("AE1C", ()))->ignore
  ["10000004", "10000005", "10000006"]->Array.forEach(id =>
    equal(run.log(1000.0, cross(id)).alerts, [])
  )
  partial(run.log(1100.0, cross("10000007")).alerts, [{"messageKey": "global.getTowers"}])
})

check("necron-ex", "requires four player markers before announcing Grand Cross", () => {
  let run = driver()
  [other.id, other.id, "10000003", "10000004", boss.id]->Array.forEach(id =>
    equal(run.log(100.0, cross(id)).alerts, [])
  )
  partial(run.log(110.0, cross(player.id)).alerts, [{"messageKey": "global.spread"}])
})

check("necron-ex", "does not assign towers when the local player is unknown", () => {
  let run = createDriver(entry, "necron-ex", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "510")))->ignore
  [player.id, other.id, "10000003", "10000004"]->Array.forEach(id =>
    equal(run.log(100.0, cross(id)).alerts, [])
  )
})

[("tank", JobIds.jobIds.pld), ("healer", JobIds.jobIds.whm)]->Array.forEach(((role, job)) =>
  check("necron-ex", `counts each personal tower hit once for a ${role}`, () => {
    let run = driver(~job=job->Int.toFloat, ())
    let row = (targetIndex, target) =>
      Input.action(
        "AF13",
        boss,
        Some({actionSequence: "00FF", targetIndex, targetCount: 2.0, target}),
      )
    run.log(1000.0, row(0.0, other))->ignore
    let personal = row(1.0, player)
    run.log(1100.0, personal)->ignore
    run.log(1200.0, personal)->ignore
    partial(run.tick(5100.0).alerts, [{"messageKey": "soakNextTower"}])
    equal(run.tick(5200.0).alerts, [])
    run.log(5400.0, personal)->ignore
    equal(run.tick(9400.0).alerts, [])
    [10000.0, 20000.0, 30000.0]->Array.forEachWithIndex(
      (at, index) => {
        run.log(at, action("AF13", ()))->ignore
        let warnings = run.tick(at +. 4000.0).alerts
        if role == "healer" && index < 2 {
          partial(warnings, [{"messageKey": "soakNextTower"}])
        } else {
          equal(warnings, [])
        }
      },
    )
  })
)

check("necron-ex", "only gives the universal first tower reminder with an unknown job", () => {
  let run = driver(~job=0.0, ())
  run.log(1000.0, action("AF13", ()))->ignore
  partial(run.tick(5000.0).alerts, [{"messageKey": "soakNextTower"}])
  run.log(10000.0, action("AF13", ()))->ignore
  equal(run.tick(14000.0).alerts, [])
})
