open EncounterTimelineScenario
let registration = registration("dt-raid-r12s")
let player = "ChangePrimaryPlayer 02:10FF0001:Player"
let cast = (ability, ~source="Lindwurm", ()) =>
  Input.cast(ability, {id: "40000001", name: source}, None, None)
let gain = (effect, ~count="00", ~target="10FF0001", ~seconds=10.0, ()) =>
  Input.gain(
    effect,
    {id: "40000001", name: "Lindwurm"},
    {id: target, name: "Player"},
    Some(count),
    Some(seconds),
  )
let action = (ability, ~source="Lindwurm", ()) =>
  Input.action(ability, {id: "40000001", name: source}, None)
let run = observations => {
  let sourceId = "r12s-test"
  Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    [Driver.wire(Input.zone(1.0, 0.0, "52F"))]->Array.concat(
      observations->Array.mapWithIndex(((elapsedMs, body), index) =>
        Driver.wire(Input.log(Int.toFloat(index + 2), elapsedMs, body))
      ),
    ),
    Some(sourceId),
    None,
  )
}
[
  ("B4F2", "Lindwurm", "idyllic", 3.0),
  ("B51C", "Lindwurm", "idyllic", 5.0),
  ("B51E", "Lindschrat", "reenactment2", 8.0),
  ("B51E", "인간형 분열체", "reenactment2", 8.0),
]->Array.forEach(((id, source, phase, vision)) =>
  check(
    "r12s",
    `recovers both timeline and trigger progress from a cut start at ${Driver.text(
        id,
      )} from ${Driver.text(source)}`,
    () => {
      let {session: current} = run([(100.0, action(id, ~source, ()))])
      equal(
        timelineFrame(current)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("p2/main"),
      )
      partial(current.sharedState, {"phase": phase, "idyllic": {"vision": vision}})
      equal(current.alerts, [])
      equal(current.contentFailures, [])
    },
  )
)

check(
  "r12s",
  "retains final progress and forecasts across duplicate and earlier recovery signals",
  () => {
    let recovered = run([(100.0, action("B51E", ~source="Lindschrat", ()))])
    let generation =
      timelineFrame(recovered.session)->Option.map(frame => frame.TimelineState.generation)
    let forecast =
      recovered.upcoming()->Array.find(row =>
        row.id->String.endsWith("/clone-mana-burst-x2-occurrence-2")
      )
    equal(forecast->Option.map(row => row.remainingMs), Some(1200.0))
    recovered.log(100.0, action("B51E", ~source="Lindschrat", ()))->ignore
    recovered.log(200.0, action("B4F2", ()))->ignore
    let current = recovered.log(300.0, action("B51C", ()))
    partial(current.sharedState, {"phase": "reenactment2", "idyllic": {"vision": 8.0}})
    equal(timelineFrame(current)->Option.map(frame => frame.TimelineState.generation), generation)
    equal(current.alerts, [])
  },
)

check(
  "r12s",
  "uses personal evidence received after a Meteor cut start for subsequent tower advice",
  () => {
    let recovered = run([(0.0, player), (100.0, action("B4F2", ())), (200.0, gain("1044", ()))])
    partial(
      recovered.session.alerts,
      [{"messageKey": "idyllicFireEarthTowerLater", "dueMs": 200.0, "severity": "info"}],
    )
    equal(recovered.tick(300.0).alerts, [])
  },
)

check("r12s", "opens the first Replication on its cast during an observed pull", () => {
  let fight = run([
    (0.0, "260 104:0:0:1:1"),
    (1.0, "260 104:0:1:0:1"),
    (450000.0, "Director 21:80000000:80000027:15:02:330A:00"),
    (460200.0, cast("B528", ())),
    (465200.0, action("B528", ())),
  ])
  let first = fight.log(473500.0, cast("B4D8", ()))
  partial(first.sharedState, {"phase": "replication1", "replicationCounter": 1.0})
  let hit = fight.log(477500.0, action("B4D8", ()))
  partial(hit.sharedState, {"phase": "replication1", "replicationCounter": 1.0})
  fight.log(490000.0, action("B4DC", ()))->ignore
  let staging = fight.log(
    535000.0,
    "AddCombatant 03:400000AB:Understudy:00:64:0000:00::14381:19201:1:1:0:0:0:0:100:100:0:0",
  )
  partial(staging.sharedState, {"phase": "replication2", "replicationCounter": 1.0})
  let second = fight.log(550000.0, cast("B4D8", ()))
  partial(second.sharedState, {"phase": "replication2", "replicationCounter": 2.0})
  equal(fight.failures, [])
})

check("r12s", "keeps a bare repeated Replication unknown and recovers from Winged Scourge", () => {
  let {session: current, frames} = run([
    (100.0, cast("B4D8", ())),
    (1300.0, cast("B4D8", ())),
    (1400.0, action("B4DC", ())),
    (2500.0, cast("B4D8", ())),
    (2600.0, action("B4DC", ())),
  ])
  partial(
    frames->Array.get(2)->Option.map(item => item.sharedState),
    {"phase": "doorboss", "replicationCounter": Null.null},
  )
  partial(
    frames->Array.get(3)->Option.map(item => item.sharedState),
    {"phase": "replication1", "replicationCounter": 1.0},
  )
  partial(current.sharedState, {"phase": "replication1", "replicationCounter": 1.0})
})

check(
  "r12s",
  "does not infer replication progress from Idyllic Dream or repeated Replication starts",
  () => {
    let {session: current} = run([
      (100.0, cast("B509", ())),
      (200.0, cast("B4D8", ())),
      (1300.0, cast("B4D8", ())),
    ])
    partial(current.sharedState, {"phase": "idyllic", "replicationCounter": Null.null})
  },
)

check("r12s", "does not restart early replication tracking from Staging during Idyllic", () => {
  let {session: current} = run([
    (100.0, action("B509", ())),
    (150.0, cast("B4E1", ())),
    (200.0, cast("B4D8", ())),
    (300.0, cast("B509", ())),
    (1400.0, cast("B4D8", ())),
    (1500.0, action("B509", ())),
  ])
  partial(current.sharedState, {"phase": "idyllic", "replicationCounter": Null.null})
})

check(
  "r12s",
  "does not assign an unobserved reenactment or advance twice on its cast and action",
  () => {
    let {session: current, frames} = run([
      (100.0, action("B4EC", ())),
      (200.0, cast("B4EC", ())),
      (300.0, action("B509", ())),
      (1400.0, cast("B4EC", ())),
      (1500.0, action("B4EC", ())),
      (2600.0, cast("B4EC", ())),
    ])
    equal(
      frames
      ->Array.get(2)
      ->Option.flatMap(item => item.sharedState)
      ->Option.flatMap(state => state->Dict.get("phase")),
      Some("doorboss"),
    )
    equal(
      frames
      ->Array.get(4)
      ->Option.flatMap(item => item.sharedState)
      ->Option.flatMap(state => state->Dict.get("phase")),
      Some("reenactment2"),
    )
    equal(current.sharedState->Option.map(item => item.phase), Some("reenactment2"))
  },
)

[("BEC0", "curtainCall"), ("B4C6", "slaughtershed"), ("B509", "idyllic")]->Array.forEach(((
  ability,
  phase,
)) =>
  check("r12s", `recovers ${ability} from its action without repeating the cast warning`, () => {
    ["Lindwurm", "린드블룸"]->Array.forEach(
      source => {
        let {session: current} = run([(100.0, action(ability, ~source, ()))])
        equal(current.sharedState->Option.map(item => item.phase), Some(phase))
        equal(current.alerts, [])
      },
    )
    different(
      run([(100.0, action(ability, ~source="Other", ()))]).session.sharedState->Option.map(
        item => item.phase,
      ),
      Some(phase),
    )
  })
)

check("r12s", "uses observed personal evidence after recovering curtain call", () => {
  let {session: current} = run([
    (0.0, player),
    (100.0, action("BEC0", ())),
    (200.0, gain("129B", ())),
    (300.0, action("B49A", ())),
  ])
  partial(current.alerts, [{"messageKey": "getHitEast", "dueMs": 300.0}])
})

check(
  "r12s",
  "collects a dodge after recovering slaughtershed and preserves it across duplicate transitions",
  () => {
    let {session: current} = run([
      (100.0, action("B4C6", ())),
      (200.0, action("B4CB", ())),
      (300.0, action("B4C6", ())),
      (400.0, action("BEC0", ())),
      (500.0, action("B4D4", ())),
    ])
    equal(current.sharedState->Option.map(item => item.phase), Some("slaughtershed"))
    partial(
      current.alerts,
      [{"messageKey": "global.rightThenLeft", "dueMs": 500.0, "durationMs": 5500.0}],
    )
  },
)

check("r12s", "keeps later progress across stale transitions and recovers anew after wipe", () => {
  let {session: current, frames} = run([
    (100.0, action("B509", ())),
    (200.0, cast("B4C6", ())),
    (300.0, action("BEC0", ())),
    (400.0, "Director 21:80000000:4000000F:00:00:00:00"),
    (500.0, action("BEC0", ())),
  ])
  equal(
    frames
    ->Array.get(3)
    ->Option.flatMap(item => item.sharedState)
    ->Option.flatMap(state => state->Dict.get("phase")),
    Some("idyllic"),
  )
  equal(frames->Array.get(4)->Option.map(item => item.sharedState), Some(Dict.make()))
  equal(current.sharedState->Option.map(item => item.phase), Some("curtainCall"))
  equal(current.sharedState->Option.flatMap(state => state->Dict.get("hasRot")), Null.null)
})

[
  ("B4D7", "global.bigAoe", "alert", 4700.0),
  ("B9C3", "global.aoe", "info", 3000.0),
  ("B9C4", "global.aoe", "info", 3000.0),
  ("B4C6", "global.bigAoe", "alert", 3000.0),
  ("B4C3", "global.bigAoe", "alert", 3000.0),
  ("B528", "global.bigAoe", "alert", 3000.0),
  ("B509", "global.bigAoe", "alert", 4700.0),
  ("B529", "global.spread", "info", 3000.0),
  ("BEC0", "baitPuddles", "info", 3000.0),
  ("B533", "global.aoe", "info", 4700.0),
]->Array.forEach(((ability, messageKey, severity, durationMs)) =>
  check("r12s", `preserves ${ability} filters, severity and duration`, () => {
    ["Lindwurm", "린드블룸"]->Array.forEach(
      source => {
        let {session: current} = run([(100.0, cast(ability, ~source, ()))])
        partial(
          current.alerts,
          [
            {
              "messageKey": messageKey,
              "severity": severity,
              "durationMs": durationMs,
              "speechKey": messageKey,
            },
          ],
        )
        equal(current.contentFailures, [])
      },
    )
    equal(run([(100.0, cast(ability, ~source="Other", ()))]).session.alerts, [])
  })
)

check("r12s", "keeps the second Hell on the clone and suppresses each Hell independently", () => {
  let {session: current, frames} = run([
    (100.0, cast("B533", ())),
    (200.0, cast("B533", ())),
    (300.0, cast("B535", ~source="Lindwurm", ())),
    (400.0, cast("B535", ~source="인간형 분열체", ())),
    (500.0, cast("B535", ~source="Lindschrat", ())),
  ])
  equal(frames->Array.get(2)->Option.map(item => item.alerts), [])
  equal(frames->Array.get(3)->Option.map(item => item.alerts), [])
  partial(
    frames->Array.get(4)->Option.map(item => item.alerts),
    [{"messageKey": "global.bigAoe", "severity": "info", "durationMs": 4700.0}],
  )
  equal(current.alerts, [])
})

[
  ("436", "frontTower", "global.dirS", "global.dirSW"),
  ("437", "rightTower", "global.dirW", "global.dirNW"),
  ("438", "rearTower", "global.dirN", "global.dirNE"),
  ("439", "leftTower", "global.dirE", "global.dirSE"),
]->Array.forEach(((count, tower, cardinal, intercardinal)) =>
  check("r12s", `uses personal DE6 count ${count} for both entrance patterns`, () => {
    let {frames} = run([
      (0.0, player),
      (100.0, gain("DE6", ~count, ())),
      (200.0, cast("B4A1", ())),
      (5199.0, cast("B4A2", ())),
      (5200.0, cast("B4A2", ())),
    ])
    partial(
      frames->Array.get(2)->Option.map(item => item.alerts),
      [{"messageKey": tower, "durationMs": 10000.0}],
    )
    partial(frames->Array.get(3)->Option.map(item => item.alerts), [{"messageKey": cardinal}])
    equal(frames->Array.get(4)->Option.map(item => item.alerts), [])
    partial(frames->Array.get(5)->Option.map(item => item.alerts), [{"messageKey": intercardinal}])
  })
)

check("r12s", "does not invent tower directions without known personal evidence", () => {
  [
    [],
    [(0.0, player), (1.0, gain("DE6", ~count="FFF", ()))],
    [(0.0, player), (1.0, gain("DE6", ~count="436", ~target="10FF0002", ()))],
  ]->Array.forEach(prefix => {
    let {session: current} = run(prefix->Array.concat([(100.0, cast("B4A1", ()))]))
    equal(current.alerts, [])
    partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
  })
  equal(run([(1.0, gain("DE6", ~count="436", ()))]).session.alerts, [])
})

[
  ("B49A", false, "safeWest"),
  ("B49B", false, "safeEast"),
  ("B49A", true, "getHitEast"),
  ("B49B", true, "getHitWest"),
]->Array.forEach(((ability, rot, messageKey)) =>
  check("r12s", `selects Curtain Call cleave ${ability} with rot=${Driver.text(rot)}`, () => {
    let observations = [(0.0, player), (100.0, cast("BEC0", ()))]
    observations->Array.push((200.0, gain(rot ? "129B" : "1299", ())))->ignore
    observations->Array.push((300.0, action(ability, ~source="린드블룸", ())))->ignore
    partial(run(observations).session.alerts, [{"messageKey": messageKey, "severity": "alert"}])
    partial(
      run([(100.0, action(ability, ()))]).session.alerts,
      [{"messageKey": ability == "B49A" ? "global.dirW" : "global.dirE"}],
    )
    partial(
      run([
        (0.0, player),
        (100.0, cast("BEC0", ())),
        (200.0, gain("129B", ~count="00", ~target="10FF0002", ())),
        (300.0, action(ability, ())),
      ]).session.alerts,
      [{"messageKey": ability == "B49A" ? "rotUnknownEast" : "rotUnknownWest"}],
    )
  })
)

["B49A", "B49B"]->Array.forEach(ability =>
  check(
    "r12s",
    `keeps conditional advice for ${ability} when the personal debuff is missing`,
    () => {
      let {session: current} = run([
        (0.0, player),
        (50.0, gain("1299", ())),
        (1000.0, action("BEC0", ())),
        (1300.0, action(ability, ())),
      ])
      partial(
        current.alerts,
        [{"messageKey": ability == "B49A" ? "rotUnknownEast" : "rotUnknownWest", "dueMs": 1300.0}],
      )
      contains(current.ruleTrace, someObject({"reason": "insufficientEvidence"}))
    },
  )
)

["en", "ko"]->Array.forEach(language =>
  checkAsync("r12s", `renders conditional cleave advice in ${language}`, async () => {
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(
      translated(i18n, "rotUnknownEast", None),
      Some(
        language == "en"
          ? "Spread — East Cleave: Rot In, Others Out"
          : "산개 — 동쪽 부채꼴: 치사세포는 맞기, 나머지는 피하기",
      ),
    )
    equal(
      translated(i18n, "rotUnknownWest", None),
      Some(
        language == "en"
          ? "Spread — West Cleave: Rot In, Others Out"
          : "산개 — 서쪽 부채꼴: 치사세포는 맞기, 나머지는 피하기",
      ),
    )
  })
)

["12A1", "12A3"]->Array.forEach(effect =>
  check("r12s", `keeps ${effect} display and speech separate`, () => {
    let prefix = effect == "12A1" ? "mutationAlpha" : "mutationBeta"
    partial(
      run([(0.0, player), (100.0, gain(effect, ()))]).session.alerts,
      [{"messageKey": prefix, "speechKey": `${Driver.text(prefix)}Speech`, "severity": "info"}],
    )
    equal(run([(100.0, gain(effect, ()))]).session.alerts, [])
  })
)

check("r12s", "uses the observed Hot-blooded duration and alarm severity only on self", () => {
  partial(
    run([
      (0.0, player),
      (100.0, gain("12A0", ~count="00", ~target="10FF0001", ~seconds=5.0, ())),
    ]).session.alerts,
    [{"messageKey": "global.stopMoving", "severity": "alarm", "durationMs": 5000.0}],
  )
  equal(
    run([
      (0.0, player),
      (100.0, gain("12A0", ~count="00", ~target="10FF0002", ~seconds=5.0, ())),
    ]).session.alerts,
    [],
  )
})

check("r12s", "warns on the resolved Refreshing Overkill and permits it again after a wipe", () => {
  let {frames, session: current} = run([
    (0.0, cast("B538", ())),
    (100.0, action("B539", ())),
    (200.0, action("B539", ())),
    (300.0, "Director 21:80034E6C:4000000F:B5D:00:00:00"),
    (400.0, action("B539", ())),
  ])
  equal(frames->Array.get(1)->Option.map(item => item.alerts), [])
  partial(
    frames->Array.get(2)->Option.map(item => item.alerts),
    [{"messageKey": "global.bigAoe", "durationMs": 5000.0}],
  )
  equal(frames->Array.get(3)->Option.map(item => item.alerts), [])
  partial(current.alerts, [{"messageKey": "global.bigAoe"}])
})

check("r12s", "clears phase, personal evidence and suppression on lifecycle invalidation", () => {
  ["reset", "sourceLost", "wipe", "zone"]->Array.forEach(kind => {
    let result = run([
      (0.0, player),
      (100.0, cast("BEC0", ())),
      (200.0, gain("129B", ())),
      (300.0, gain("DE6", ~count="436", ())),
    ])
    let clearLine =
      kind == "wipe" ? "Director 21:80034E6C:4000000F:B5D:00:00:00" : "Territory 01:123:Other"
    let invalidation = if kind == "wipe" || kind == "zone" {
      Driver.wire({
        "kind": "log",
        "imported": false,
        "line": `[12:00:00.000] ${clearLine}`,
        "elapsedMs": 400.0,
      })
    } else {
      Driver.wire({"kind": kind, "elapsedMs": 400.0})
    }
    let cleared = result.next(invalidation)
    equal(cleared.sharedState, Some(Dict.make()))
    equal(cleared.alerts, [])
  })
})

checkAsync("r12s", "translates Korean speech independently of the English UI", async () => {
  let instance = await ContentRuntime.createI18n("en", registration.catalogs)
  equal(
    translatedMessage(instance, "mutationAlpha", Some({language: "ko"})),
    Some("변이세포 α 대상자"),
  )
  equal(
    translatedMessage(instance, "mutationAlphaSpeech", Some({language: "ko"})),
    Some("변이세포 알파 대상자"),
  )
})

check("r12s", "keeps each Ravenous Reach in its original phase across late target rows", () => {
  let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
  let (first, late) = Input.twoTargetRows("B49A", boss, "1101")
  let (next, last) = Input.twoTargetRows("B49A", boss, "1102")
  let result = run([(0.0, player), (100.0, first)])
  partial(result.session.alerts, [{"messageKey": "global.dirW"}])
  equal(result.log(200.0, late).alerts, [])
  result.log(500.0, cast("BEC0", ()))->ignore
  result.log(600.0, gain("129B", ()))->ignore
  equal(result.log(700.0, first).alerts, [])
  partial(result.log(800.0, last).alerts, [{"messageKey": "getHitEast"}])
  equal(result.log(900.0, next).alerts, [])
})

check("r12s", "ignores late Heavy Slam targets beyond the grouping window", () => {
  let (first, late) = Input.twoTargetRows("B4E7", {id: "40000001", name: "Lindwurm"}, "4101")
  let result = run([(100.0, first)])
  partial(result.session.alerts, [{"messageKey": "replicationHeavySlam"}])
  equal(result.log(1200.0, late).alerts, [])
})

check("r12s", "late targets cannot advance Skinsplitter before its next execution", () => {
  let (first, late) = Input.twoTargetRows("B4BC", {id: "40000001", name: "Lindwurm"}, "4102")
  let result = run([(100.0, first), (1200.0, late)])
  partial(result.session.sharedState, {"flesh": {"splits": 1}})
  result.log(1300.0, action("B4BC", ()))->ignore
  partial(result.session.sharedState, {"flesh": {"splits": 2}})
})
