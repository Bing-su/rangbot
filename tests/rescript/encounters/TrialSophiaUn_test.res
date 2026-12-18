open EncounterTimelineScenario
let sophia: Input.actor = {id: "40000001", name: "Sophia"}
let first: Input.actor = {id: "40000002", name: "The First Demiurge"}
let second: Input.actor = {id: "40000003", name: "The Second Demiurge"}
let third: Input.actor = {id: "40000004", name: "The Third Demiurge"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
type clone = {id: string, name: string, x: float, y: float}
let cloneSpawns: array<clone> = [
  {id: "40000010", name: "Aion Teleos", x: -10.0, y: -9.0},
  {id: "40000011", name: "Aion Teleos", x: 10.0, y: -9.0},
  {id: "40000012", name: "Aion Teleos", x: -10.0, y: 9.0},
  {id: "40000013", name: "Aion Teleos", x: 10.0, y: 9.0},
]
let registered = () => {
  let registration = registration("ew-trial-sophia-un")

  registration
}
let driver = (~job=JobIds.jobIds.drg->Int.toFloat, ()) => {
  let run = createDriver(registered(), "sophia-un", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "461")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run.log(0.0, "260 104:0:0:1:0")->ignore
  run
}
let cloneRow = (source: Input.actor, x, y, ~removed=false, ()) => {
  let lineType = removed ? "RemoveCombatant 04" : "AddCombatant 03"
  `${lineType}:${Driver.text(source.id)}:${Driver.text(
      source.name,
    )}:00:64:0000:00::0:0:100:100:0:0:0:0:${Driver.text(x)}:${Driver.text(y)}:0:0`
}
let tether = (source: Input.actor, id) => {
  `Tether 23:${Driver.text(source.id)}:${Driver.text(source.name)}:${Driver.text(
      sophia.id,
    )}:${Driver.text(sophia.name)}:0000:0000:${id}:0000:0000:0000`
}
let scale = (offset): Input.actor => {
  {name: "Sophia", id: hex(1073745920.0 +. offset)}
}
let scaleSetup = () => {
  let fields = Input.action("7DA2", scale(3.0), None)->String.split("|")
  fields->Array.setUnsafe(LogLineDefinitions.fieldIndex("21", "x"), "-55.0637")
  fields->Array.setUnsafe(LogLineDefinitions.fieldIndex("21", "y"), "3.523648")
  fields->Array.join("|")
}
let eventNames = (run: Driver.driver) => {
  let document =
    timelineFrame(run.session)->Option.getOrThrow->(frame => frame.TimelineState.document)
  let events = TimelinePlan.byId(document)
  run.upcoming()->Array.map(({id, remainingMs}) => (
    events->Map.get(id)->Option.map(event => event.TimelineScopes.name)->Option.getOr(""),
    remainingMs,
  ))
}
let visibleAlerts = (frame: SessionFrame.t) => {
  presentAlerts([], frame.alertChanges).visible->Array.concat(frame.alerts)
}
let warningTexts = async frame => {
  let translator = await ContentRuntime.createI18n("en", registered().catalogs)
  visibleAlerts(frame)->Array.map(alert =>
    {
      "text": translatedMessage(
        translator,
        alert.messageKey,
        Some({language: "en", values: ?renderValues(alert)}),
      )->Option.getOr(""),
      "severity": severity(alert),
      "durationMs": duration(alert),
    }
  )
}
[
  (Input.cast("7DAA", sophia, None, None), "global.awayFromFront", "alert"),
  (Input.cast("7DA6", sophia, None, None), "global.getUnder", "info"),
  (Input.cast("7DA8", sophia, None, None), "global.getOut", "alert"),
  (Input.cast("7DB0", second, None, None), "global.lookAwayFrom", "alert"),
  (Input.cast("7DBE", sophia, Some(player), None), "global.tankBusterOnYou", "alert"),
  (Input.cast("7DBE", sophia, Some(other), None), "global.tankSwap", "alarm"),
]->Array.forEach(((line, messageKey, severity)) =>
  check("sophia-un", `preserves the direct warning for ${Driver.text(line)}`, () => {
    partial(
      driver(~job=JobIds.jobIds.pld->Int.toFloat, ()).log(100.0, line).alerts,
      [{"messageKey": messageKey, "severity": severity, "dueMs": 100.0}],
    )
  })
)

[
  (Input.cast("7DB2", third, None, None), "Get behind lancer"),
  (Input.cast("7D9F", first, Some(player), None), "Infusion on YOU"),
  (Input.cast("7D9F", first, Some(other), None), "Infusion on Other"),
]->Array.forEach(((line, text)) =>
  checkAsync(
    "sophia-un",
    `preserves the rendered direct call for ${Driver.text(line)}`,
    async () => {
      let run = driver()
      partial(await warningTexts(run.log(100.0, line)), [{"text": text, "severity": "info"}])
    },
  )
)

check(
  "sophia-un",
  "keeps the opening leads and syncs the clone wave and intermission normally",
  () => {
    let run = driver()
    run.log(0.0, "260 104:0:1:0:1")->ignore
    contains(eventNames(run), ("Thunder II", 12000.0))
    equal(run.tick(17399.0).alerts, [])
    partial(
      run.tick(17400.0).alerts,
      [{"messageKey": "global.knockback", "severity": "alert", "dueMs": 17400.0}],
    )
    let clone: Input.actor = {id: "40000010", name: "Aion Teleos"}
    run.log(50000.0, cloneRow(clone, 10.0, -9.0, ()))->ignore
    contains(eventNames(run), ("Thunder II/III", 7600.0))
    contains(eventNames(run), ("Execute", 23800.0))
    run.log(100000.0, Input.action("7DB8", sophia, None))->ignore
    contains(eventNames(run), ("Horizontal Kenoma/Vertical Kenoma", 10300.0))
  },
)

[false, true]->Array.forEach(observed =>
  check(
    "sophia-un",
    `anchors the unique Scales return with the opening observed: ${Driver.text(observed)}`,
    () => {
      let run = driver()
      if observed {
        run.log(0.0, "260 104:0:1:0:1")->ignore
        run.log(100000.0, Input.action("7DB8", sophia, None))->ignore
      }
      let returnAt = observed ? 190000.0 : 5000.0
      run.log(
        returnAt,
        Input.action("7D9C", sophia, Some({targetIndex: 1.0, targetCount: 2.0})),
      )->ignore
      contains(eventNames(run), ("The Scales Of Wisdom", 17500.0))
      contains(eventNames(run), ("Quasar (Snapshot)", 30800.0))
      let bait = returnAt +. 24800.0
      equal(run.tick(bait -. 1.0).alerts, [])
      partial(run.tick(bait).alerts, [{"severity": "info", "dueMs": bait}])
    },
  )
)

[false, true]->Array.forEach(seen =>
  check(
    "sophia-un",
    `keeps the upcoming rotation on the observed Execute clock: ${Driver.text(seen)}`,
    () => {
      let run = driver()
      run.log(5000.0, Input.action("7D9C", sophia, None))->ignore
      let executeAt = 5000.0 +. (639000.0 -. 250000.0)
      if seen {
        run.log(
          executeAt,
          Input.action("7DA4", sophia, Some({targetIndex: 1.0, targetCount: 2.0})),
        )->ignore
      } else {
        run.tick(executeAt)->ignore
      }
      contains(eventNames(run), ("Cintamani x3", seen ? 8800.0 : 11900.0))
      equal(run.failures, [])
    },
  )
)

checkAsync(
  "sophia-un",
  "uses the clone tether order for Execute and clears quadrants after its resolved hit",
  async () => {
    let run = driver()
    let northwest = at(cloneSpawns, 0)
    let northeast = at(cloneSpawns, 1)
    let southwest = at(cloneSpawns, 2)
    let southeast = at(cloneSpawns, 3)
    let execute = Input.cast("7DA4", sophia, None, Some({castTimeSeconds: 2.7}))
    let decisions = [
      {
        "start": 1000.0,
        "thunder": [northwest, northeast],
        "aero": [southwest, southeast],
        "expected": /Northwest.*Northeast|NW.*NE/i,
      },
      {
        "start": 50000.0,
        "thunder": [southwest, southeast],
        "aero": [northwest, northeast],
        "expected": /Southwest.*Southeast|SW.*SE/i,
      },
    ]->Array.map(sample => {
      let start = sample["start"]
      let thunder = sample["thunder"]
      let aero = sample["aero"]
      let expected = sample["expected"]

      cloneSpawns->Array.forEachWithIndex(
        (clone, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(start +. index, cloneRow((clone :> Input.actor), clone.x, clone.y, ()))->ignore
        },
      )
      partial(
        run.log(start +. 100.0, Input.action("7D9D", sophia, None)).alerts,
        [{"severity": "info"}],
      )
      run.log(start +. 1000.0, Input.cast("7DA5", (northwest :> Input.actor), None, None))->ignore
      thunder->Array.forEach(
        clone => {
          run.log(start +. 1500.0, tether((clone :> Input.actor), "002D"))->ignore
        },
      )
      aero->Array.forEach(
        clone => {
          run.log(start +. 3000.0, tether((clone :> Input.actor), "002D"))->ignore
        },
      )
      let warning = run.log(start +. 7000.0, execute)
      run.log(
        start +. 9700.0,
        Input.action("7DA4", sophia, Some({targetIndex: 1.0, targetCount: 2.0})),
      )->ignore
      cloneSpawns->Array.forEach(
        clone => {
          run.log(
            start +. 10000.0,
            cloneRow((clone :> Input.actor), clone.x, clone.y, ~removed=true, ()),
          )->ignore
        },
      )
      partial(
        run.log(start +. 14699.0, Input.action("7D9D", sophia, None)).alerts,
        [{"messageKey": "avoidHeadLaser"}],
      )
      run.tick(start +. 14700.0)->ignore
      equal(run.log(start +. 14800.0, Input.action("7D9D", sophia, None)).alerts, [])
      {"warning": warning, "expected": expected}
    })
    let _ = await Promise.all(
      decisions->Array.map(async sample => {
        let warning = sample["warning"]
        let expected = sample["expected"]
        let alerts = await warningTexts(warning)
        partial(alerts, [{"severity": "alert", "durationMs": 2700.0}])
        expectMatch(alerts->Array.get(0)->Option.map(item => item["text"]), expected)
      }),
    )
    equal(run.failures, [])
  },
)

[
  {
    "label": "complete wave",
    "extraTethers": [(at(cloneSpawns, 3) :> Input.actor)],
    "safe": Some("NW"),
  },
  {
    "label": "complete wave with unrelated tether",
    "extraTethers": [(at(cloneSpawns, 3) :> Input.actor), other],
    "safe": Some("NW"),
  },
  {"label": "omitted Aero", "extraTethers": [], "safe": None},
  {"label": "duplicated Aero", "extraTethers": [(at(cloneSpawns, 2) :> Input.actor)], "safe": None},
  {"label": "unrelated tether replacing Aero", "extraTethers": [other], "safe": None},
]->Array.forEach(sample => {
  let label = sample["label"]
  let extraTethers = sample["extraTethers"]
  let safe = sample["safe"]
  check(
    "sophia-un",
    `requires four distinct clone tethers before naming the safe quadrant (${Driver.text(label)})`,
    () => {
      let run = driver()
      let northwest = at(cloneSpawns, 0)
      let northeast = at(cloneSpawns, 1)
      let southwest = at(cloneSpawns, 2)
      cloneSpawns->Array.forEach(
        clone => {
          run.log(100.0, cloneRow((clone :> Input.actor), clone.x, clone.y, ()))->ignore
        },
      )
      run.log(300.0, tether((northwest :> Input.actor), "002D"))->ignore
      run.log(400.0, Input.cast("7DA5", (northwest :> Input.actor), None, None))->ignore
      [(northeast :> Input.actor), (southwest :> Input.actor)]
      ->Array.concat(extraTethers)
      ->Array.forEach(
        clone => {
          run.log(2000.0, tether((clone :> Input.actor), "002D"))->ignore
        },
      )
      let execute = run.log(5000.0, Input.cast("7DA4", sophia, None, None))
      let alerts = safe == None ? [] : [{"messageKey": "executeSingle", "values": {"first": safe}}]
      partial(visibleAlerts(execute), alerts)
      equal(
        execute.ruleTrace
        ->Array.filter(({reason}) => reason == "insufficientEvidence")
        ->Array.length,
        safe == None ? 1 : 0,
      )
    },
  )
})

checkAsync(
  "sophia-un",
  "recovers Quasar after the clones disappear without either Execute row",
  async () => {
    let run = driver()
    cloneSpawns->Array.forEach(clone => {
      run.log(100.0, cloneRow((clone :> Input.actor), clone.x, clone.y, ()))->ignore
    })
    run.log(200.0, scaleSetup())->ignore
    cloneSpawns->Array.forEach(clone => {
      run.log(
        20000.0,
        cloneRow((clone :> Input.actor), clone.x, clone.y, ~removed=true, ()),
      )->ignore
    })
    equal(run.log(45000.0, Input.action("7D9D", sophia, None)).alerts, [])
    [4.0, 5.0, 0.0]->Array.forEach(offset => {
      run.log(46000.0, tether(scale(offset), "0011"))->ignore
    })
    partial(await warningTexts(run.tick(46500.0)), [{"text": "Go East (Soft Tilt)"}])
  },
)

checkAsync(
  "sophia-un",
  "announces the unequal Quasar split from tethers and an equal split from the blue cast",
  async () => {
    let run = driver()
    run.log(100.0, scaleSetup())->ignore
    [4.0, 5.0, 0.0]->Array.forEach(offset => {
      run.log(200.0, tether(scale(offset), "0011"))->ignore
    })
    equal(run.tick(699.0).alerts, [])
    partial(
      await warningTexts(run.tick(700.0)),
      [{"text": "Go East (Soft Tilt)", "severity": "alert", "durationMs": 12000.0}],
    )
    equal(visibleAlerts(run.log(800.0, Input.cast("7DA3", scale(0.0), None, None))), [])
    run.log(12000.0, Input.action("7DA3", scale(0.0), None))->ignore
    run.log(20000.0, tether(scale(0.0), "0011"))->ignore
    run.log(20001.0, tether(scale(4.0), "0011"))->ignore
    equal(run.tick(20500.0).alerts, [])
    partial(
      await warningTexts(run.log(21000.0, Input.cast("7DA3", scale(4.0), None, None))),
      [{"text": "Go West (Hard Tilt)", "severity": "alert", "durationMs": 10000.0}],
    )
    equal(run.failures, [])
  },
)

[
  {"label": "one-sided tether set", "observedSetup": true, "otherScale": 4.0},
  {"label": "setup unobserved", "observedSetup": false, "otherScale": 0.0},
  {"label": "tether outside the scale map", "observedSetup": true, "otherScale": 8.0},
]->Array.forEach(sample => {
  let observedSetup = sample["observedSetup"]
  let otherScale = sample["otherScale"]
  let label = sample["label"]
  check(
    "sophia-un",
    `does not invent a Quasar direction or throw with ${Driver.text(label)}`,
    () => {
      let run = driver()
      if observedSetup {
        run.log(100.0, scaleSetup())->ignore
      }
      run.log(200.0, tether(scale(otherScale), "0011"))->ignore
      run.log(201.0, tether(scale(4.0), "0011"))->ignore
      let decision = run.tick(700.0)
      equal(visibleAlerts(decision), [])
      partial(decision.ruleTrace, [{"reason": "insufficientEvidence"}])
      equal(visibleAlerts(run.log(2100.0, Input.cast("7DA3", scale(4.0), None, None))), [])
      equal(run.failures, [])
    },
  )
})

checkAsync(
  "sophia-un",
  "keeps collecting actual tether evidence after the 500ms decision",
  async () => {
    let run = driver()
    run.log(100.0, scaleSetup())->ignore
    run.log(200.0, tether(scale(0.0), "0011"))->ignore
    equal(visibleAlerts(run.tick(700.0)), [])
    run.log(750.0, tether(scale(4.0), "0011"))->ignore
    partial(
      await warningTexts(run.log(800.0, Input.cast("7DA3", scale(4.0), None, None))),
      [{"text": "Go West (Hard Tilt)", "durationMs": 10000.0}],
    )
  },
)

checkAsync(
  "sophia-un",
  "replaces and voices the early Quasar warning when the blue cast disproves it",
  async () => {
    let run = driver()
    run.log(100.0, scaleSetup())->ignore
    [0.0, 1.0, 4.0]->Array.forEach(offset => {
      run.log(200.0, tether(scale(offset), "0011"))->ignore
    })
    let early = run.tick(700.0)
    partial(await warningTexts(early), [{"text": "Go West (Soft Tilt)"}])
    let unrelated = run.log(750.0, Input.cast("7DA3", scale(8.0), None, None))
    equal(unrelated.alertChanges, [])
    equal(unrelated.alerts, [])
    let corrected = run.log(800.0, Input.cast("7DA3", scale(0.0), None, None))
    equal(presentAlerts(visibleAlerts(early), corrected.alertChanges).visible, [])
    partial(corrected.alerts, [{"speechKey": "tiltCorrection"}])
    partial(await warningTexts(corrected), [{"text": "Correction, go East"}])
    let korean = await ContentRuntime.createI18n("ko", registered().catalogs)
    equal(
      translatedMessage(
        korean,
        "tiltCorrection",
        Some({values: dict{"side": ContentRuntime.Text("east")}}),
      ),
      Some("정정, 동쪽으로"),
    )
    equal(visibleAlerts(run.log(900.0, Input.cast("7DA3", scale(0.0), None, None))), [])
  },
)

[
  {"tethers": [4.0, 5.0, 6.0, 0.0], "messages": []},
  {
    "tethers": [4.0, 5.0, 6.0, 7.0, 0.0, 1.0],
    "messages": [{"messageKey": "tiltHard", "values": {"side": "east"}}],
  },
]->Array.forEach(sample => {
  let tethers = sample["tethers"]
  let messages = sample["messages"]
  check(
    "sophia-un",
    `distinguishes meteors from hard tilt at the same-time blue cast (${Driver.text(tethers)})`,
    () => {
      let run = driver()
      run.log(100.0, scaleSetup())->ignore
      tethers->Array.forEach(
        offset => {
          run.log(200.0, tether(scale(offset), "0011"))->ignore
        },
      )
      let atCast = run.log(700.0, Input.cast("7DA3", scale(0.0), None, None))
      let atDeadline = run.tick(700.0)
      partial(visibleAlerts(atCast)->Array.concat(visibleAlerts(atDeadline)), messages)
      excludes(
        atCast.ruleTrace->Array.concat(atDeadline.ruleTrace),
        someObject({"reason": "insufficientEvidence"}),
      )
      equal(run.failures, [])
    },
  )
})
