open FieldContentScenario
let ruminator: Input.actor = {id: "40000001", name: "Ruminator"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other Player"}
type encounterRun = {run: Driver.driver, registration: EncounterRegistry.registration}
let hunt = (mark, zone, ~logLanguage="en", ()) => {
  let registration = registration(`ew-hunt-${mark}`)

  let run = createDriver(registration, `hunt-${mark}`, Some(logLanguage), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, zone)))->ignore
  ({run, registration}: encounterRun)
}
let combat = (run: Driver.driver, at, active) => {
  run.log(at, active ? "260 104:0:1:0:1" : "260 104:0:0:0:1")
}
let trace = (run: Driver.driver, ~offset=0.0, ~omit=?, ()) => {
  let observations = [
    (100.0, "68FA"),
    (200.0, "68FC"),
    (300.0, "68FD"),
    (400.0, "68FC"),
    (500.0, "68FD"),
  ]
  observations->Array.forEach(((at, ability)) => {
    if Some(at) != omit {
      run.log(offset +. at, Input.cast(ability, ruminator, None, None))->ignore
    }
  })
}
check(
  "northern-hunts",
  "uses observed combat and both effect formats for Storsie’s aspect signals",
  () => {
    let {run} = hunt("storsie", "3BC", ~logLanguage="ko", ())
    let storsie: Input.actor = {id: "40000001", name: "스토르시에"}
    let beforeCombat = Input.action("6ADA", storsie, None)
    equal(run.log(100.0, beforeCombat).alerts, [])
    combat(run, 200.0, true)->ignore
    equal(run.log(250.0, beforeCombat).alerts, [])
    partial(
      run.log(300.0, Input.action("6ADA", storsie, None)).alerts,
      [{"messageKey": "global.getBehind", "dueMs": 300.0}],
    )
    let wind = Input.action("6ADB", storsie, Some({targetIndex: 1.0, targetCount: 3.0}))
    partial(run.log(400.0, wind).alerts, [{"messageKey": "global.getIn"}])
    equal(run.log(450.0, wind).alerts, [])
    combat(run, 500.0, false)->ignore
    equal(run.log(600.0, Input.action("6ADC", storsie, None)).alerts, [])
    equal(run.failures, [])
  },
)

[
  ("6B7D", "missileOnYou", "missileOther", "missileUnknown"),
  ("6B7E", "ringOnYou", "ringOther", "ringUnknown"),
]->Array.forEach(((ability, self, away, unknown)) =>
  check(
    "northern-hunts",
    `chooses Minerva's ${ability} instructions only for an identified target`,
    () => {
      let {run} = hunt("minerva", "3BE", ())
      let minerva: Input.actor = {id: "40000001", name: "Minerva"}
      combat(run, 10.0, true)->ignore
      partial(
        run.log(20.0, Input.cast(ability, minerva, Some(player), None)).alerts,
        [{"messageKey": unknown, "severity": "alert"}],
      )
      run.log(
        30.0,
        `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
      )->ignore
      partial(
        run.log(40.0, Input.cast(ability, minerva, Some(player), None)).alerts,
        [{"messageKey": self, "severity": "alarm"}],
      )
      partial(
        run.log(50.0, Input.cast(ability, minerva, Some(other), None)).alerts,
        [{"messageKey": away, "severity": "alert"}],
      )
      partial(
        run.log(60.0, Input.cast(ability, minerva, None, None)).alerts,
        [{"messageKey": unknown, "severity": "alert"}],
      )
      partial(
        run.log(70.0, Input.cast(ability, minerva, Some({...other, name: ""}), None)).alerts,
        [{"messageKey": away, "severity": "alert"}],
      )
      partial(
        run.log(80.0, Input.cast(ability, minerva, Some(minerva), None)).alerts,
        [{"messageKey": unknown, "severity": "alert"}],
      )
      let zeroTarget: Input.actor = {id: "00000000", name: ""}
      partial(
        run.log(90.0, Input.cast(ability, minerva, Some(zeroTarget), None)).alerts,
        [{"messageKey": unknown, "severity": "alert"}],
      )
    },
  )
)

[
  ("68FE", ["out", "in", "out", "in"], ["6901", "6900", "6901"]),
  ("6923", ["in", "out", "in", "out"], ["6637", "6638", "6637"]),
]->Array.forEach(((opening, order, impacts)) =>
  check(
    "northern-hunts",
    `warns after every nonfinal ${opening} impact in arrival order on a complete Ruminator sequence`,
    () => {
      let {run} = hunt("ruminator", "3BF", ())
      trace(run, ())->ignore
      combat(run, 550.0, true)->ignore
      let first = at(order, 0)
      let second = at(order, 1)
      let third = at(order, 2)
      let fourth = at(order, 3)
      partial(
        run.log(600.0, Input.cast(opening, ruminator, None, None)).alerts,
        [
          someObject({
            "messageKey": "sequence",
            "severity": "info",
            "durationMs": 5000.0,
            "values": {"first": first, "second": second, "third": third, "fourth": fourth},
          }),
          someObject({
            "messageKey": first == "in" ? "global.getIn" : "global.getOut",
            "severity": "alert",
          }),
        ],
      )
      let firstHit = Input.action(
        opening,
        ruminator,
        Some({actionSequence: "A1", targetIndex: 1.0, targetCount: 3.0}),
      )
      partial(
        run.log(2000.0, firstHit).alerts,
        [{"messageKey": second == "in" ? "global.getIn" : "global.getOut", "severity": "info"}],
      )
      let duplicate = Input.action(opening, ruminator, Some({actionSequence: "000000a1"}))
      equal(run.log(3100.0, duplicate).alerts, [])
      impacts->Array.forEachWithIndex(
        (impact, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(3300.0 +. index *. 1300.0, Input.action(impact, ruminator, None))->ignore
        },
      )
      equal(
        run.alerts->Array.slice(~start=2)->Array.map(({messageKey, dueMs}) => (messageKey, dueMs)),
        [
          (second == "in" ? "global.getIn" : "global.getOut", 2000.0),
          (third == "in" ? "global.getIn" : "global.getOut", 3300.0),
          (fourth == "in" ? "global.getIn" : "global.getOut", 4600.0),
        ],
      )
      equal(run.failures, [])
    },
  )
)

[100.0, 200.0, 300.0, 400.0, 500.0]->Array.forEach(omit =>
  check(
    "northern-hunts",
    `withholds Ruminator's order when a trace cast at ${Driver.text(omit)} ms is omitted`,
    () => {
      let {run} = hunt("ruminator", "3BF", ())
      trace(run, ~omit, ())->ignore
      combat(run, 550.0, true)->ignore
      partial(
        run.log(600.0, Input.cast("6923", ruminator, None, None)).alerts,
        [{"messageKey": "global.dirUnknown"}],
      )
      equal(run.log(2000.0, Input.action("6923", ruminator, None)).alerts, [])
    },
  )
)

[
  ("68FE", "6901", "6900", "global.getIn"),
  ("6923", "6637", "6638", "global.getOut"),
]->Array.forEach(((opening, repeatedHit, thirdHit, next)) =>
  check(
    "northern-hunts",
    `recovers Ruminator's next dodge from ${opening} when its cast is missing`,
    () => {
      let {run} = hunt("ruminator", "3BF", ())
      trace(run, ())->ignore
      combat(run, 550.0, true)->ignore
      let first = Input.action(
        opening,
        ruminator,
        Some({actionSequence: "A1", targetIndex: 1.0, targetCount: 3.0}),
      )
      partial(
        run.log(2000.0, first).alerts,
        [{"messageKey": next, "severity": "info", "dueMs": 2000.0}],
      )
      let sibling = Input.action(opening, ruminator, Some({actionSequence: "000000a1"}))
      equal(run.log(2100.0, sibling).alerts, [])
      let third = next == "global.getIn" ? "global.getOut" : "global.getIn"
      partial(
        run.log(3300.0, Input.action(repeatedHit, ruminator, None)).alerts,
        [{"messageKey": third, "severity": "info", "dueMs": 3300.0}],
      )
      partial(
        run.log(4600.0, Input.action(thirdHit, ruminator, None)).alerts,
        [{"messageKey": next, "severity": "info", "dueMs": 4600.0}],
      )
      equal(run.log(5900.0, Input.action(repeatedHit, ruminator, None)).alerts, [])
      equal(run.alerts->Array.length, 3)
    },
  )
)

check(
  "northern-hunts",
  "withholds the next dodge when Ruminator's cast and a needed indicator are both missing",
  () => {
    let {run} = hunt("ruminator", "3BF", ())
    trace(run, ~omit=400.0, ())->ignore
    combat(run, 550.0, true)->ignore
    equal(run.log(2000.0, Input.action("6923", ruminator, None)).alerts, [])
  },
)

[200.0, 300.0, 400.0, 500.0]->Array.forEach(omit =>
  check(
    "northern-hunts",
    `keeps Ruminator's independently corroborated Advance opening when the indicator at ${Driver.text(
        omit,
      )} ms is omitted`,
    () => {
      let {run} = hunt("ruminator", "3BF", ())
      trace(run, ~omit, ())->ignore
      combat(run, 550.0, true)->ignore
      let {alerts} = run.log(600.0, Input.cast("68FE", ruminator, None, None))
      equal(
        alerts->Array.map(({messageKey, ?speechKey}) => (messageKey, speechKey)),
        [("global.getOut", Some("global.getOut"))],
      )
      equal(run.log(2000.0, Input.action("68FE", ruminator, None)).alerts, [])
    },
  )
)

check(
  "northern-hunts",
  "clears Ruminator's order when a hit contradicts the resolution type",
  () => {
    let {run} = hunt("ruminator", "3BF", ())
    trace(run, ())->ignore
    combat(run, 550.0, true)->ignore
    run.log(600.0, Input.cast("6923", ruminator, None, None))->ignore
    equal(run.log(3300.0, Input.action("6900", ruminator, None)).alerts, [])
    equal(run.log(4600.0, Input.action("6638", ruminator, None)).alerts, [])
    partial(
      run.log(6000.0, Input.cast("68FE", ruminator, None, None)).alerts,
      [{"messageKey": "global.dirUnknown"}],
    )
  },
)

check(
  "northern-hunts",
  "recovers from a skipped Ruminator hit when the next observed ID identifies a later step",
  () => {
    let {run} = hunt("ruminator", "3BF", ())
    trace(run, ())->ignore
    combat(run, 550.0, true)->ignore
    run.log(600.0, Input.cast("6923", ruminator, None, None))->ignore
    partial(
      run.log(2000.0, Input.action("6923", ruminator, None)).alerts,
      [{"messageKey": "global.getOut"}],
    )
    partial(
      run.log(4600.0, Input.action("6638", ruminator, None)).alerts,
      [{"messageKey": "global.getOut"}],
    )
    let finalHit = Input.action(
      "6637",
      ruminator,
      Some({actionSequence: "A2", targetIndex: 2.0, targetCount: 3.0}),
    )
    equal(run.log(6000.0, finalHit).alerts, [])
    equal(
      run.log(6100.0, Input.action("6637", ruminator, Some({actionSequence: "000000a2"}))).alerts,
      [],
    )
  },
)

check(
  "northern-hunts",
  "waits for a distinct Ruminator hit to resolve a repeated ID after a missing opening",
  () => {
    let {run} = hunt("ruminator", "3BF", ())
    trace(run, ())->ignore
    combat(run, 550.0, true)->ignore
    run.log(600.0, Input.cast("6923", ruminator, None, None))->ignore
    equal(run.log(3300.0, Input.action("6637", ruminator, None)).alerts, [])
    partial(
      run.log(4600.0, Input.action("6638", ruminator, None)).alerts,
      [{"messageKey": "global.getOut", "severity": "info", "dueMs": 4600.0}],
    )
    equal(run.log(6000.0, Input.action("6637", ruminator, None)).alerts, [])
  },
)

[
  ("single-target", [None]),
  ("terminal first", [Some(2.0)]),
  ("all targets", [Some(0.0), Some(1.0), Some(2.0)]),
]->Array.forEach(((_label, firstRows)) =>
  check(
    "northern-hunts",
    `ignores delayed Ruminator rows during a fresh trace after an idle ${_label} observation`,
    () => {
      let {run} = hunt("ruminator", "3BF", ())
      let row = targetIndex =>
        Input.action(
          "6637",
          ruminator,
          Some(
            targetIndex == None
              ? {actionSequence: "A1"}
              : {actionSequence: "000000a1", ?targetIndex, targetCount: 3.0},
          ),
        )
      combat(run, 10.0, true)->ignore
      firstRows->Array.forEachWithIndex(
        (target, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(20.0 +. index, row(target))->ignore
        },
      )
      for roundIndex in 30 to 99 {
        let at = Int.toFloat(roundIndex)
        run.log(at, Input.action("6638", ruminator, None))->ignore
      }
      trace(run, ~offset=1000.0, ())->ignore
      run.log(1510.0, row(Some(0.0)))->ignore
      run.log(1520.0, row(Some(1.0)))->ignore
      partial(
        run.log(1600.0, Input.cast("68FE", ruminator, None, None)).alerts,
        [{"messageKey": "sequence"}, {"messageKey": "global.getOut"}],
      )
    },
  )
)

check(
  "northern-hunts",
  "starts a fresh Ruminator sequence after an abandoned one and ignores old sibling rows",
  () => {
    let {run} = hunt("ruminator", "3BF", ())
    trace(run, ())->ignore
    combat(run, 550.0, true)->ignore
    run.log(600.0, Input.cast("6923", ruminator, None, None))->ignore
    run.log(2000.0, Input.action("6923", ruminator, Some({actionSequence: "A1"})))->ignore
    combat(run, 2200.0, false)->ignore
    trace(run, ~offset=3000.0, ())->ignore
    let sibling = Input.action(
      "6923",
      ruminator,
      Some({actionSequence: "000000a1", targetIndex: 2.0, targetCount: 3.0}),
    )
    equal(run.log(3700.0, sibling).alerts, [])
    combat(run, 3800.0, true)->ignore
    partial(
      run.log(3900.0, Input.cast("68FE", ruminator, None, None)).alerts,
      [{"messageKey": "sequence"}, {"messageKey": "global.getOut"}],
    )
    partial(
      run.log(5200.0, Input.action("68FE", ruminator, None)).alerts,
      [{"messageKey": "global.getIn"}],
    )
    equal(run.failures, [])
  },
)

check(
  "northern-hunts",
  "does not transfer Ruminator’s observation to a replacement actor after a zone change",
  () => {
    let {run} = hunt("ruminator", "3BF", ())
    trace(run, ())->ignore
    combat(run, 550.0, true)->ignore
    let replacement = {...ruminator, id: "40000002"}
    partial(
      run.log(600.0, Input.cast("68FE", replacement, None, None)).alerts,
      [{"messageKey": "global.dirUnknown"}],
    )
    trace(run, ~offset=1000.0, ())->ignore
    run.log(1600.0, "Territory 01:3BC:Labyrinthos")->ignore
    run.log(1700.0, "Territory 01:3BF:Mare Lamentorum")->ignore
    combat(run, 1800.0, true)->ignore
    partial(
      run.log(1900.0, Input.cast("68FE", ruminator, None, None)).alerts,
      [{"messageKey": "global.dirUnknown"}],
    )
  },
)

check(
  "northern-hunts",
  "consumes Ruminator impacts during combat exit and warns on the correct step after re-entry",
  () => {
    let {run} = hunt("ruminator", "3BF", ())
    trace(run, ())->ignore
    combat(run, 550.0, true)->ignore
    run.log(600.0, Input.cast("6923", ruminator, None, None))->ignore
    combat(run, 1500.0, false)->ignore
    equal(run.log(2000.0, Input.action("6923", ruminator, None)).alerts, [])
    combat(run, 2300.0, true)->ignore
    partial(
      run.log(3300.0, Input.action("6637", ruminator, None)).alerts,
      [{"messageKey": "global.getIn", "severity": "info"}],
    )
    partial(
      run.log(4600.0, Input.action("6638", ruminator, None)).alerts,
      [{"messageKey": "global.getOut", "severity": "info"}],
    )
  },
)

checkAsync(
  "northern-hunts",
  "renders Ruminator’s four-step forecast in both languages and speaks only the first step",
  async () => {
    let {run, registration} = hunt("ruminator", "3BF", ())
    trace(run, ())->ignore
    combat(run, 550.0, true)->ignore
    let {alerts} = run.log(600.0, Input.cast("6923", ruminator, None, None))
    let sequence = at(alerts, 0)
    let first = at(alerts, 1)
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(sequence.speechKey, None)
    equal(
      translatedMessage(i18n, "sequence", Some({language: "en", values: ?renderValues(sequence)})),
      Some("In => Out => In => Out"),
    )
    equal(
      translatedMessage(i18n, "sequence", Some({language: "ko", values: ?renderValues(sequence)})),
      Some("안으로 => 밖으로 => 안으로 => 밖으로"),
    )
    partial(first, {"speechKey": "global.getIn"})
  },
)

[
  ("hulder", "3BC", "훌드라", "69C1", "global.awayFromFront", "info"),
  ("hulder", "3BC", "훌드라", "69C3", "followCharge", "info"),
  ("hulder", "3BC", "훌드라", "69C4", "global.getUnder", "alert"),
  ("hulder", "3BC", "훌드라", "69C5", "global.aoe", "info"),
  ("hulder", "3BC", "훌드라", "69C6", "global.tankBusterOnPlayer", "info"),
  ("storsie", "3BC", "스토르시에", "6AE1", "global.tankBusterOnPlayer", "info"),
  ("aegeiros", "3BE", "아이게이로스", "6C3C", "outAndBehind", "alarm"),
  ("aegeiros", "3BE", "아이게이로스", "6C40", "getFront", "alert"),
  ("lunatender-queen", "3BF", "루나텐더 여왕", "6AE3", "global.lookAway", "info"),
  ("lunatender-queen", "3BF", "루나텐더 여왕", "6AE9", "lookTowards", "info"),
  ("lunatender-queen", "3BF", "루나텐더 여왕", "6AE4", "global.getUnder", "info"),
  ("lunatender-queen", "3BF", "루나텐더 여왕", "6AEB", "global.getUnder", "info"),
  ("lunatender-queen", "3BF", "루나텐더 여왕", "6AE5", "global.getOut", "alert"),
  ("lunatender-queen", "3BF", "루나텐더 여왕", "6AEA", "global.getOut", "alert"),
  ("lunatender-queen", "3BF", "루나텐더 여왕", "6AE6", "global.outOfMelee", "info"),
  ("mousse-princess", "3BF", "무스 공주", "6ABB", "global.tankBusterOnPlayer", "info"),
  ("mousse-princess", "3BF", "무스 공주", "6AB9", "global.outOfMelee", "info"),
  ("gurangatch", "3C1", "구랑가치", "6B65", "global.rightThenLeft", "alarm"),
  ("gurangatch", "3C1", "구랑가치", "6B66", "global.leftThenRight", "alarm"),
  ("gurangatch", "3C1", "구랑가치", "6B78", "global.aoe", "info"),
  ("petalodus", "3C1", "페탈로두스", "69BC", "global.getOut", "alert"),
  ("petalodus", "3C1", "페탈로두스", "69BD", "global.awayFromFront", "alert"),
  ("ophioneus", "3C1", "오피오네우스", "6AD4", "global.tankBusterOnPlayer", "info"),
  ("ophioneus", "3C1", "오피오네우스", "6AD6", "global.goLeft", "alert"),
  ("ophioneus", "3C1", "오피오네우스", "6AD7", "global.goRight", "alert"),
  ("ophioneus", "3C1", "오피오네우스", "6AD8", "global.getUnder", "info"),
  ("ophioneus", "3C1", "오피오네우스", "6AD9", "global.getOut", "alert"),
  ("ophioneus", "3C1", "오피오네우스", "6ACD", "followJump", "alert"),
  ("ophioneus", "3C1", "오피오네우스", "6ACE", "awayFromJump", "alert"),
  ("ruminator", "3BF", "되새기는 자", "6902", "global.aoe", "info"),
]->Array.forEach(((mark, zone, name, ability, messageKey, severity)) =>
  check("northern-hunts", `matches ${mark}'s localized ${zone} ${name} cast ${ability}`, () => {
    let {run} = hunt(mark, zone, ~logLanguage="ko", ())
    let source: Input.actor = {id: "40000001", name}
    let cast = Input.cast(ability, source, Some(other), None)
    equal(run.log(50.0, cast).alerts, [])
    combat(run, 100.0, true)->ignore
    equal(
      run.log(150.0, Input.cast(ability, {...source, name: "Other"}, Some(other), None)).alerts,
      [],
    )
    partial(
      run.log(200.0, cast).alerts,
      [{"messageKey": messageKey, "severity": severity, "dueMs": 200.0}],
    )
    equal(run.failures, [])
  })
)

[
  ("B18", "awayFromRight"),
  ("B1A", "awayFromBack"),
  ("B19", "awayFromLeft"),
  ("B8E", "awayFromFront"),
]->Array.forEach(((effect, messageKey)) =>
  check("northern-hunts", `displays Mousse Princess's ${effect} flank for six seconds`, () => {
    let {run} = hunt("mousse-princess", "3BF", ())
    combat(run, 20.0, true)->ignore
    let source: Input.actor = {id: "40000001", name: "Mousse Princess"}
    partial(
      run.log(100.0, Input.gain(effect, source, source, None, None)).alerts,
      [{"messageKey": messageKey, "severity": "info", "durationMs": 6000.0}],
    )
  })
)

[(JobIds.jobIds.pld->Int.toFloat, true), (JobIds.jobIds.whm->Int.toFloat, false)]->Array.forEach(((
  job,
  canInterrupt,
)) =>
  check(
    "northern-hunts",
    `checks interrupt capability for Petalodus as job ${Driver.text(job)}`,
    () => {
      let {run} = hunt("petalodus", "3C1", ())
      run.next(
        Driver.wire({
          "kind": "playerSnapshot",
          "playerId": player.id,
          "playerName": player.name,
          "job": job,
          "elapsedMs": 1.0,
        }),
      )->ignore
      combat(run, 20.0, true)->ignore
      let source: Input.actor = {id: "40000001", name: "Petalodus"}
      partial(
        run.log(100.0, Input.cast("69B7", source, None, None)).alerts,
        canInterrupt
          ? [{"messageKey": "global.interruptTarget", "values": {"target": "Petalodus"}}]
          : [],
      )
    },
  )
)

check(
  "northern-hunts",
  "gives role-independent Waterga instructions only when the target is known",
  () => {
    let {run} = hunt("petalodus", "3C1", ())
    let source: Input.actor = {id: "40000001", name: "Petalodus"}
    combat(run, 10.0, true)->ignore
    partial(
      run.log(20.0, Input.cast("69BB", source, Some(player), None)).alerts,
      [{"messageKey": "waterUnknown", "severity": "alert"}],
    )
    run.log(
      30.0,
      `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
    )->ignore
    partial(
      run.log(40.0, Input.cast("69BB", source, Some(player), None)).alerts,
      [{"messageKey": "waterOnYou", "severity": "alarm"}],
    )
    partial(
      run.log(50.0, Input.cast("69BB", source, Some(other), None)).alerts,
      [{"messageKey": "waterOther", "severity": "alert"}],
    )
    partial(
      run.log(60.0, Input.cast("69BB", source, Some({...other, name: ""}), None)).alerts,
      [{"messageKey": "waterOther", "severity": "alert"}],
    )
    partial(
      run.log(70.0, Input.cast("69BB", source, Some({...player, name: ""}), None)).alerts,
      [{"messageKey": "waterOnYou", "severity": "alarm"}],
    )
    partial(
      run.log(80.0, Input.cast("69BB", source, Some(source), None)).alerts,
      [{"messageKey": "waterUnknown", "severity": "alert"}],
    )
    partial(
      run.log(90.0, Input.cast("69BB", source, None, None)).alerts,
      [{"messageKey": "waterUnknown", "severity": "alert"}],
    )
  },
)
