open EncounterTimelineScenario
let registration = registration("dt-trial-valigarmanda")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Valigarmanda"}
let beacon: Input.actor = {id: "40000002", name: "Flame-kissed Beacon"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~language="en", ()) => {
  let run = createDriver(entry, "valigarmanda", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4AB")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": "10000001",
      "playerName": "Player",
      "job": JobIds.jobIds.pld->Int.toFloat,
    }),
  )->ignore
  run
}
let sphere = (id, y, ~name="Arcane Sphere", ()) => {
  `AddCombatant 03:${id}:${Driver.text(name)}:0:64:0000:0::0:0:1:1:0:0:0:0:100:${y}:0:0`
}
[
  ("95C2", "storm-ice", "skyruin-storm-phase-5198"),
  ("8D41", "ice-storm", "skyruin-ice-phase-10198"),
]->Array.forEach(((id, route, event)) =>
  check(
    "valigarmanda",
    `starts on combat entry and selects the ${id} opening route on an early HP push`,
    () => {
      let run = driver()
      equal(running(run.log(10.0, "260 104:0:1:0:1")), Some(false))
      run.log(20.0, "260 104:0:0:1:0")->ignore
      equal(
        timelineFrame(run.log(30.0, "260 104:0:1:0:1"))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("opening/main"),
      )
      equal(
        timelineFrame(run.log(85000.0, Input.cast(id, boss, None, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("opening/" ++ route),
      )
      partial(at(run.upcoming(), 0), {"id": `opening/${route}/${event}`, "remainingMs": 11400.0})
      equal(
        timelineFrame(run.log(255000.0, Input.action("9691", boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("intermission/beacons"),
      )
    },
  )
)

check(
  "valigarmanda",
  "recovers the beacon loop from Ruin Foretold and exits at the Flame-kissed Beacon",
  () => {
    let run = driver()
    equal(
      timelineFrame(run.log(1000.0, Input.action("9691", boss, None)))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("intermission/beacons"),
    )
    equal(
      run.upcoming()->Array.slice(~start=0, ~end=4)->Array.map(({remainingMs}) => remainingMs),
      [8100.0, 14100.0, 20100.0, 26100.0],
    )
    run.log(15200.0, Input.action("8D61", boss, None))->ignore
    equal(
      timelineFrame(run.tick(15300.0))->Option.flatMap(frame => frame.TimelineState.timelineError),
      None,
    )
    equal(
      timelineFrame(run.log(48100.0, Input.action("9565", beacon, None)))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("intermission/aftermath"),
    )
    equal(
      run.upcoming()->Array.slice(~start=0, ~end=3)->Array.map(({remainingMs}) => remainingMs),
      [16000.0, 24600.0, 32600.0],
    )
  },
)

check("valigarmanda", "recovers the aftermath from the boss signal without a beacon packet", () => {
  let run = driver(~language="ko", ())
  let koreanBoss: Input.actor = {...boss, name: "발리가르만다"}
  equal(
    timelineFrame(run.log(1000.0, Input.action("95B3", koreanBoss, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("intermission/aftermath"),
  )
  partial(
    at(run.upcoming(), 0),
    {"id": "intermission/aftermath/tulidisaster-1-18160", "remainingMs": 12100.0},
  )
})

[
  ("95C2", "8D41", "storm-first", "ice-second", 108700.0),
  ("8D41", "95C2", "ice-first", "storm-second", 107200.0),
]->Array.forEach(((first, second, firstStep, secondStep, offset)) =>
  check("valigarmanda", `restarts ${first} from its observed recurrence even when late`, () => {
    let run = driver()
    run.log(1000.0, Input.action("9565", beacon, None))->ignore
    let opening = 73500.0
    equal(
      timelineFrame(run.log(opening, Input.cast(first, boss, None, None)))->Option.flatMap(
        frame => frame.TimelineState.phaseId,
      ),
      Some("reprise/" ++ firstStep),
    )
    equal(
      timelineFrame(
        run.log(opening +. offset +. 1000.0, Input.cast(second, boss, None, None)),
      )->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("reprise/" ++ secondStep),
    )
    equal(run.upcoming()->Array.get(0)->Option.map(row => row.remainingMs), Some(11400.0))
    equal(
      timelineFrame(run.log(450000.0, Input.cast(first, boss, None, None)))->Option.flatMap(
        frame => frame.TimelineState.phaseId,
      ),
      Some("reprise/" ++ firstStep),
    )
    equal(run.upcoming()->Array.get(0)->Option.map(row => row.remainingMs), Some(11400.0))
    run.log(460000.0, wipe)->ignore
    equal(run.upcoming(), [])
  })
)

[
  ("en", "Arcane Sphere", "Middle Row, Back Half"),
  ("ko", "입체마법진", "가운데 줄, 뒷부분"),
]->Array.forEach(((language, name, text)) =>
  checkAsync(
    "valigarmanda",
    `identifies the unoccupied storm lane in ${language} after one second`,
    async () => {
      let run = driver(~language, ())
      run.log(100.0, Input.action("8D43", boss, None))->ignore
      let occupied = ["87.5", "92.5", "97.5", "107.5", "112.5"]
      occupied->Array.forEachWithIndex(
        (y, ordinal) => {
          let index = Int.toFloat(ordinal)
          equal(
            run.log(
              200.0 +. index *. 50.0,
              sphere("4000001" ++ Driver.text(index), y, ~name, ()),
            ).alerts,
            [],
          )
        },
      )
      equal(run.tick(1199.0).alerts, [])
      partial(
        run.tick(1200.0).alerts,
        [
          {
            "messageKey": "middleBack",
            "speechKey": "middleBack",
            "dueMs": 1200.0,
            "severity": "alert",
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(translated(i18n, "middleBack", None), Some(text))
    },
  )
)

check(
  "valigarmanda",
  "uses generic guidance for missing or duplicate lanes, then collects the next wave independently",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("95C2", boss, None, None))->ignore
    ["87.5", "92.5", "97.5", "107.5", "107.5", ""]->Array.forEachWithIndex((y, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(200.0 +. index *. 50.0, sphere("4000001" ++ Driver.text(index), y, ()))->ignore
    })
    partial(run.tick(1200.0).alerts, [{"messageKey": "dodgeSpheres", "dueMs": 1200.0}])
    ["87.5", "92.5", "97.5", "102.5", "107.5"]->Array.forEachWithIndex((y, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(2500.0 +. index *. 50.0, sphere("4000002" ++ Driver.text(index), y, ()))->ignore
    })
    partial(run.tick(3500.0).alerts, [{"messageKey": "southBack", "dueMs": 3500.0}])
  },
)

check(
  "valigarmanda",
  "switches sphere guidance for ice and suppresses the rest of the one-second wave",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("95C2", boss, None, None))->ignore
    let (storm, late) = Input.twoTargetRows("8D43", boss, "1234")
    run.log(150.0, storm)->ignore
    run.log(200.0, sphere("40000012", "87.5", ()))->ignore
    run.log(300.0, Input.cast("8D41", boss, None, None))->ignore
    run.log(350.0, late)->ignore
    partial(
      run.log(400.0, sphere("40000013", "87.5", ())).alerts,
      [{"messageKey": "dodgeStarLines", "dueMs": 400.0}],
    )
    equal(run.log(500.0, sphere("40000014", "92.5", ())).alerts, [])
    equal(run.tick(1200.0).alerts, [])
  },
)

[("00020001", "frontRight"), ("00200010", "backLeft")]->Array.forEach(((flags, key)) =>
  check("valigarmanda", `decodes Northern Cross ${flags} from arena location 02`, () => {
    let run = driver()
    equal(run.log(100.0, `257 101:800375A9:${flags}:03:F3:0000`).alerts, [])
    partial(
      run.log(200.0, `257 101:800375A9:${flags}:02:F3:0000`).alerts,
      [{"messageKey": key, "dueMs": 200.0, "durationMs": 8000.0}],
    )
  })
)

check(
  "valigarmanda",
  "reads Ice Talon's marker during the 200 ms delay and consumes it once",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("8D58", boss, None, None))->ignore
    run.log(200.0, "TargetIcon 1B:10000001:Player:0000:0000:0158:0000:0000:0000")->ignore
    equal(run.tick(299.0).alerts, [])
    partial(run.tick(300.0).alerts, [{"messageKey": "global.tankBusterOnYou", "dueMs": 300.0}])
    run.log(500.0, Input.cast("8D58", boss, None, None))->ignore
    partial(run.tick(700.0).alerts, [{"messageKey": "tankBusters", "dueMs": 700.0}])
  },
)

check(
  "valigarmanda",
  "delivers the three Tulidisaster warnings at their original offsets and cancels on wipe",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("8D65", boss, None, None))->ignore
    equal(run.tick(5099.0).alerts, [])
    [5100.0, 13600.0, 21600.0]->Array.forEach(dueMs => {
      partial(run.tick(dueMs).alerts, [{"messageKey": "global.bigAoe", "dueMs": dueMs}])
    })
    run.log(22000.0, Input.cast("8D65", boss, None, None))->ignore
    run.log(23000.0, wipe)->ignore
    equal(run.tick(45000.0).alerts, [])
  },
)

check(
  "valigarmanda",
  "calamitous-cry-stack names only the primary target even when it arrives last",
  () => {
    let run = driver()
    let (primary, secondary) = Input.twoTargetRows("87A2", boss, "1010")
    equal(run.log(1000.0, secondary).alerts, [])
    partial(run.log(1100.0, primary).alerts, [{"messageKey": "global.stackOnPlayer"}])
  },
)
