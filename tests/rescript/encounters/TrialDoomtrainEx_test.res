open EncounterTimelineScenario
let registration = registration("dt-trial-doomtrain-ex")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Doomtrain"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let koBoss: Input.actor = {...boss, name: "글라시아 라볼라스"}
let hail = "40000020"
let train = "40000030"
let driver = (~language="en", ()) => {
  let run = createDriver(entry, "doomtrain-ex", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "51C")))->ignore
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
let pull = (run: Driver.driver) => {
  run.log(100.0, "260 104:0:0:1:0")->ignore
  run.log(200.0, "260 104:0:1:0:1")->ignore
}
let marker = (id, ~target=boss, ()) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
let move = (id, x, y, ~moveType="0000", ()) => {
  `270 10E:${id}:0:00:${moveType}:${Driver.text(x)}:${Driver.text(y)}:0`
}
let turret = x => {
  `StartsCasting 14:40000010:Kinematic Turret:B271:Electray:E0000000::3.0:${Driver.text(x)}:0:0:0`
}
check(
  "doomtrain-ex",
  "warns two seconds before the first Third Rail and calls movement on the hit",
  () => {
    let run = driver()
    pull(run)->ignore
    equal(
      timelineFrame(run.log(200000.0, Input.action("B24C", boss, None)))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("train/restored"),
    )
    equal(run.tick(268999.0).alerts, [])
    partial(run.tick(269000.0).alerts, [{"messageKey": "global.baitPuddles", "dueMs": 269000.0}])
    partial(
      run.log(
        271000.0,
        Input.action("B261", boss, None)->String.replaceRegExp(/^21\|/, "22|"),
      ).alerts,
      [{"messageKey": "global.move", "severity": "alert", "dueMs": 271000.0}],
    )
  },
)

[true, false]->Array.forEach(early =>
  check(
    "doomtrain-ex",
    `uses the add enrage route with an early name toggle: ${Driver.text(early)}`,
    () => {
      let run = driver(~language="ko", ())
      pull(run)->ignore
      let enrageAt = early ? 225200.0 : 235000.0
      equal(
        timelineFrame(run.tick(enrageAt -. 1.0))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("train/opening"),
      )
      let frame = early
        ? run.log(enrageAt, Input.nameToggle({id: "40000010", name: "에테르 구체"}, "00"))
        : run.tick(enrageAt)
      equal(
        timelineFrame(frame)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("train/add-enrage"),
      )
      equal(remaining(run, "/runaway-train-enrage-20193"), Some(19300.0))
      equal(
        timelineFrame(
          run.log(frame.elapsedMs +. 4200.0, Input.action("B24C", koBoss, None)),
        )->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("train/add-enrage"),
      )
    },
  )
)

[
  ("B283", "/lightning-burst-5433", 9900.0),
  ("B284", "/derail-6831", 11100.0),
  ("B285", "/derail-7602", 11600.0),
]->Array.forEach(((id, next, lead)) =>
  check(
    "doomtrain-ex",
    `recovers the restored schedule from ${id} without using an ambiguous action`,
    () => {
      let run = driver()
      equal(
        timelineFrame(run.log(100.0, Input.action("B257", boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        None,
      )
      equal(
        timelineFrame(run.log(200.0, Input.action("B24C", boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        None,
      )
      equal(
        timelineFrame(run.log(300.0, Input.action(id, boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("train/restored"),
      )
      equal(remaining(run, next), Some(lead))
    },
  )
)

checkAsync(
  "doomtrain-ex",
  "stores partners, prepends the observed turret side on car two, and warns for tankbusters",
  async () => {
    let run = driver()
    run.log(100.0, Input.cast("B237", boss, None, None))->ignore
    run.log(200.0, Input.cast("B260", boss, None, None))->ignore
    run.log(300.0, turret(90.0))->ignore
    let alert = at(run.log(400.0, Input.cast("B266", boss, None, None)).alerts, 0)
    partial(alert, {"messageKey": "expressSecondCar", "durationMs": 11100.0, "dueMs": 400.0})
    let (en, ko) = await Promise.all2((
      ContentRuntime.createI18n("en", entry.catalogs),
      ContentRuntime.createI18n("ko", entry.catalogs),
    ))
    let options: ContentRuntime.messageOptions = {values: ?renderValues(alert)}
    equal(
      translatedMessage(en, "expressSecondCar", Some(options)),
      Some("LoS West => Knockback => Dodge Lasers => Stack With Partner"),
    )
    equal(
      translatedMessage(ko, "expressSecondCar", Some(options)),
      Some("서쪽 상자 => 넉백 => 레이저 피하기 => 파트너와 쉐어"),
    )
    partial(
      run.log(2000.0, turret(110.0)).alerts,
      [{"messageKey": "turretsThenBusters", "values": {"side": "east"}, "durationMs": 9200.0}],
    )
    equal(run.log(2100.0, turret(90.0)).alerts, [])
  },
)

check(
  "doomtrain-ex",
  "tracks car six turret counts separately and only appends the authored tankbuster followup",
  () => {
    let run = driver()
    let (arrival, late) = Input.twoTargetRows("B285", boss, "1234")
    run.log(100.0, arrival)->ignore
    run.log(200.0, Input.cast("B28F", boss, None, None))->ignore
    run.log(250.0, late)->ignore
    run.log(300.0, Input.cast("B25F", boss, None, None))->ignore
    partial(
      run.log(400.0, turret(90.0)).alerts,
      [{"messageKey": "turretAvoid", "values": {"side": "west"}}],
    )
    partial(run.log(1500.0, turret(110.0)).alerts, [{"messageKey": "upAndDodge"}])
    partial(run.log(2600.0, turret(90.0)).alerts, [{"messageKey": "downAndDodge"}])
    partial(
      run.log(4000.0, Input.cast("B280", boss, None, None)).alerts,
      [{"messageKey": "expressThenBusters", "values": {"movement": "pull", "stored": "spread"}}],
    )
    partial(
      run.log(8000.0, Input.cast("B266", boss, None, None)).alerts,
      [{"messageKey": "expressLastCar"}],
    )
  },
)

[("0096", "S"), ("00FA", "WSW")]->Array.forEach(((speed, direction)) =>
  check(
    "doomtrain-ex",
    `predicts the add train's ${speed} movement and consumes the personal marker`,
    () => {
      let run = driver()
      run.log(100.0, move(train, -400.0, -425.0, ~moveType=speed, ()))->ignore
      partial(
        run.log(200.0, marker("027F", ())).alerts,
        [{"messageKey": "trainDirection", "values": {"direction": direction}}],
      )
      run.log(210.0, marker("019C", ~target=player, ()))->ignore
      partial(
        run.log(220.0, marker("027D", ())).alerts,
        [
          {
            "messageKey": "trainAssignment",
            "values": {"assignment": "cleave", "direction": direction},
            "durationMs": 6500.0,
          },
        ],
      )
      run.log(2000.0, marker("019C", ~target=other, ()))->ignore
      partial(
        run.log(2100.0, marker("027E", ())).alerts,
        [
          {
            "messageKey": "trainAssignment",
            "values": {"assignment": "spread", "direction": "Unknown"},
          },
        ],
      )
    },
  )
)

[true, false]->Array.forEach(phaseObserved =>
  check(
    "doomtrain-ex",
    `rearms Hail after stacks when the car transition is observed=${Driver.text(phaseObserved)}`,
    () => {
      let run = driver()
      if phaseObserved {
        run.log(100.0, Input.action("B284", boss, None))->ignore
      }
      run.log(200.0, Input.cast("B9A7", boss, None, None))->ignore
      run.log(210.0, `261 105:Add:${hail}:BNpcID:4A36`)->ignore
      let prior = Input.action("B258", boss, None)
      run.log(215.0, prior)->ignore
      run.log(220.0, Input.action("B259", boss, None))->ignore
      run.log(225.0, prior)->ignore
      partial(
        run.log(600.0, move(hail, 110.0, 250.0, ())).alerts,
        [
          {
            "messageKey": "hailSafe",
            "dueMs": 600.0,
            "values": {"side": "E"},
            "durationMs": 10500.0,
          },
        ],
      )
      equal(hasProperty(at(run.session.alerts, 0), "countdownMs"), false)
      equal(run.log(12000.0, move(hail, 100.0, 260.0, ())).alerts, [])
      run.log(12100.0, Input.action("B292", boss, None))->ignore
      partial(
        run.log(12101.0, move(hail, 100.0, 260.0, ())).alerts,
        [
          {
            "messageKey": "hailSafe",
            "dueMs": 12101.0,
            "values": {"side": "S"},
            "durationMs": 10500.0,
          },
        ],
      )
    },
  )
)

check(
  "doomtrain-ex",
  "calls the second Psychokinesis tankbusters and resumes bait calls on car six",
  () => {
    let run = driver()
    partial(
      run.log(100.0, Input.cast("B264", boss, None, None)).alerts,
      [{"messageKey": "spreadThenBait"}],
    )
    partial(
      run.log(1000.0, Input.cast("B264", boss, None, None)).alerts,
      [{"messageKey": "spreadThenBusters", "durationMs": 7000.0}],
    )
    run.log(2000.0, Input.action("B285", boss, None))->ignore
    run.log(2100.0, Input.cast("B28F", boss, None, None))->ignore
    partial(
      run.log(10000.0, Input.cast("B264", boss, None, None)).alerts,
      [{"messageKey": "spreadThenBait"}],
    )
  },
)

check("doomtrain-ex", "recovers the success route on Shockwave after missing the add exit", () => {
  let run = driver()
  pull(run)->ignore
  equal(
    timelineFrame(run.tick(236000.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("train/add-enrage"),
  )
  equal(
    timelineFrame(run.log(237000.0, Input.action("B283", boss, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("train/restored"),
  )
  equal(remaining(run, "/lightning-burst-5433"), Some(9900.0))
})

check(
  "doomtrain-ex",
  "an assignment spends the prediction and unlocks speed changes for the same train",
  () => {
    let run = driver()
    let speed = (time, id, moveType) =>
      run.log(time, move(id, -400.0, -425.0, ~moveType, ()))->ignore
    let predict = time => run.log(time, marker("027F", ())).alerts
    let assign = time => run.log(time, marker("027D", ())).alerts
    speed(100.0, train, "0096")
    run.log(110.0, marker("019C", ~target=player, ()))->ignore
    partial(predict(120.0), [{"messageKey": "trainDirection", "values": {"direction": "S"}}])
    speed(130.0, train, "00FA")
    partial(
      assign(140.0),
      [{"messageKey": "trainAssignment", "values": {"direction": "S", "assignment": "cleave"}}],
    )
    speed(150.0, "40000031", "00FA")
    partial(predict(160.0), [{"messageKey": "trainDirection", "values": {"direction": "S"}}])
    partial(
      assign(170.0),
      [{"messageKey": "trainAssignment", "values": {"direction": "S", "assignment": "healers"}}],
    )
    speed(180.0, train, "00FA")
    partial(predict(190.0), [{"messageKey": "trainDirection", "values": {"direction": "WSW"}}])
    equal(run.failures, [])
  },
)
