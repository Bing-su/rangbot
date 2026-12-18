open EncounterTimelineScenario
type enrageCase = {language: string, nameplateAt?: float, enrageAt: float, source: Input.actor}
let registration = registration("dt-trial-doomtrain")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Doomtrain"}
let player: Input.actor = {id: "10000001", name: "Player"}
let hail = "40000020"
let train = "40000030"
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let koBoss: Input.actor = {...boss, name: "글라시아 라볼라스"}
let driver = (~language="en", ()) => {
  let run = createDriver(entry, "doomtrain", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "51B")))->ignore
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
let move = (id, x, y, ~moveType="0000", ()) => {
  `270 10E:${id}:0:00:${Driver.text(moveType)}:${Driver.text(x)}:${Driver.text(y)}:0`
}
check("doomtrain", "enters the successful add exit before the timed failure route", () => {
  let run = driver()
  pull(run)->ignore
  equal(
    timelineFrame(run.log(248000.0, Input.action("B24C", boss, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("train/car-four"),
  )
  equal(remaining(run, "/runaway-train-5151"), Some(15100.0))
  equal(
    timelineFrame(run.tick(261200.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("train/car-four"),
  )
})

(
  [
    {language: "en", enrageAt: 261200.0, source: boss},
    {language: "ko", nameplateAt: 252200.0, enrageAt: 252200.0, source: koBoss},
  ]: array<enrageCase>
)->Array.forEach(({language, ?nameplateAt, enrageAt, source}) =>
  check(
    "doomtrain",
    `branches to add enrage on the first available route in ${Driver.text(language)}`,
    () => {
      let run = driver(~language, ())
      pull(run)->ignore
      equal(
        timelineFrame(run.tick(enrageAt -. 1.0))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("train/opening"),
      )
      let frame = switch nameplateAt {
      | None => run.tick(enrageAt)
      | Some(atMs) =>
        run.log(atMs, Input.nameToggle({id: "40000010", name: "에테르 구체"}, "00"))
      }
      equal(
        timelineFrame(frame)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("train/add-enrage"),
      )
      equal(remaining(run, "/runaway-train-enrage-20193"), Some(19300.0))
      equal(
        timelineFrame(
          run.log(enrageAt +. 4200.0, Input.action("B24C", source, None)),
        )->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("train/add-enrage"),
      )
    },
  )
)

[-800.0, 0.0, 800.0]->Array.forEach(drift =>
  check(
    "doomtrain",
    `recovers and repeats car five with cast drift ${Driver.text(drift)}ms`,
    () => {
      let run = driver()
      equal(
        timelineFrame(run.log(1000.0, Input.action("B24F", boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("train/car-four"),
      )
      equal(remaining(run, "/arcane-revelation-5405"), Some(7300.0))
      run.log(2000.0, wipe)->ignore
      equal(
        timelineFrame(run.log(3000.0, Input.action("B24C", boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        None,
      )
      equal(
        timelineFrame(run.log(4000.0, Input.action("B257", boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("train/car-five-entry"),
      )
      equal(
        timelineFrame(run.tick(10700.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("train/car-five"),
      )
      let nextCycle = 116600.0 +. drift
      let repeat =
        drift == 0.0
          ? run.tick(nextCycle)
          : run.log(nextCycle, Input.cast("B9A7", boss, None, None))
      equal(
        timelineFrame(repeat)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("train/car-five"),
      )
      equal(remaining(run, "/arcane-revelation-6049"), Some(1400.0))
    },
  )
)

checkAsync(
  "doomtrain",
  "predicts the add cleave from a personal data0 marker and current train pose",
  async () => {
    let run = driver()
    run.log(100.0, move(train, -400.0, -425.0, ~moveType="0096", ()))->ignore
    let prefix = `TargetIcon 1B:${Driver.text(boss.id)}:${Driver.text(boss.name)}:0000:0000:0282:`
    equal(run.log(200.0, prefix ++ "10000002:0000:0000").alerts, [])
    let alert = at(
      run.log(220.0, Driver.text(prefix ++ Driver.text(player.id)) ++ ":0000:0000").alerts,
      0,
    )
    partial(
      alert,
      {
        "messageKey": "addTrainCleave",
        "countdownMs": 7600.0,
        "dueMs": 220.0,
        "values": {"direction": "ESE"},
      },
    )
    let (en, ko) = await Promise.all2((
      ContentRuntime.createI18n("en", entry.catalogs),
      ContentRuntime.createI18n("ko", entry.catalogs),
    ))
    equal(
      translatedMessage(en, "addTrainCleave", Some({values: ?renderValues(alert)})),
      Some("Tank cleave on YOU from ESE"),
    )
    equal(
      translatedMessage(ko, "addTrainCleave", Some({values: ?renderValues(alert)})),
      Some("광역 탱버 대상자 동남동 방향"),
    )
  },
)

let hailSetup = () => {
  let run = driver()
  run.log(100.0, Input.action("B24C", boss, None))->ignore
  run.log(200.0, Input.cast("B9A7", boss, None, None))->ignore
  run.log(210.0, `261 105:Add:${hail}:BNpcID:4A36`)->ignore
  run
}
[
  ("B258", 7500.0, "hail.N"),
  ("B259", 10500.0, "hail.E"),
  ("B25A", 13500.0, "hail.S"),
]->Array.forEach(((ability, duration, key)) =>
  check("doomtrain", `reacts to the first observed Hail movement for ${ability}`, () => {
    let run = hailSetup()
    run.log(300.0, Input.action(ability, boss, None)->String.replaceRegExp(/^21\|/, "22|"))->ignore
    equal(run.log(500.0, move("40000021", 110.0, 250.0, ())).alerts, [])
    partial(
      run.log(600.0, move(hail, 110.0, 250.0, ())).alerts,
      [{"messageKey": key, "dueMs": 600.0, "durationMs": duration, "countdownMs": duration}],
    )
    equal(run.log(700.0, move(hail, 110.0, 250.0, ())).alerts, [])
  })
)

check(
  "doomtrain",
  "rearms Hail a second after the cast and preserves the previous landing side",
  () => {
    let run = hailSetup()
    run.log(300.0, Input.action("B259", boss, None))->ignore
    run.log(600.0, move(hail, 110.0, 250.0, ()))->ignore
    run.log(12000.0, Input.cast("B25B", boss, None, None))->ignore
    equal(run.log(12999.0, move(hail, 100.0, 260.0, ())).alerts, [])
    run.tick(13000.0)->ignore
    partial(
      run.log(13001.0, move(hail, 100.0, 260.0, ())).alerts,
      [{"messageKey": "hail.S", "dueMs": 13001.0, "countdownMs": 10500.0}],
    )
  },
)

check("doomtrain", "delays Unlimited Express and Shockwave from their own packets", () => {
  let run = driver()
  equal(run.log(100.0, Input.cast("B237", boss, None, None)).alerts, [])
  equal(run.tick(2799.0).alerts, [])
  partial(run.tick(2800.0).alerts, [{"messageKey": "global.aoe", "dueMs": 2800.0}])
  let shockwave = index =>
    Input.action("B24E", boss, Some({actionSequence: "AB", targetIndex: index, targetCount: 2.0}))
  equal(run.log(3000.0, shockwave(1.0)).alerts, [])
  equal(run.log(3100.0, shockwave(0.0)).alerts, [])
  partial(run.tick(5700.0).alerts, [{"messageKey": "global.aoe", "dueMs": 5700.0}])
  equal(run.tick(5800.0).alerts, [])
})

check("doomtrain", "recovers the success route on Shockwave after missing the add exit", () => {
  let run = driver()
  pull(run)->ignore
  equal(
    timelineFrame(run.tick(262000.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("train/add-enrage"),
  )
  equal(
    timelineFrame(run.log(263000.0, Input.action("B24F", boss, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("train/car-four"),
  )
  equal(remaining(run, "/arcane-revelation-5405"), Some(7300.0))
})

check("doomtrain", "finds the fourth car from fresh Hail movement after mid-fight entry", () => {
  let run = driver()
  run.log(200.0, Input.cast("B9A7", boss, None, None))->ignore
  run.log(210.0, `261 105:Add:${hail}:BNpcID:4A36`)->ignore
  run.log(300.0, Input.action("B259", boss, None))->ignore
  partial(
    run.log(600.0, move(hail, 110.0, 250.0, ())).alerts,
    [{"messageKey": "hail.E", "dueMs": 600.0, "countdownMs": 10500.0}],
  )
})

check("doomtrain", "a late Hail target cannot replace the new movement count", () => {
  let run = hailSetup()
  let prior = Input.action("B258", boss, None)
  run.log(300.0, prior)->ignore
  run.log(400.0, Input.action("B25A", boss, None))->ignore
  run.log(500.0, prior)->ignore
  partial(
    run.log(600.0, move(hail, 110.0, 250.0, ())).alerts,
    [{"messageKey": "hail.S", "countdownMs": 13500.0}],
  )
})
