open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "The Ultima Weapon"}
let marker: Input.actor = {id: "40000002", name: ""}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let registered = () => {
  let registration = registration("ew-trial-ultima-un")

  registration
}
let driver = (~job=JobIds.jobIds.pld->Int.toFloat, ()) => {
  let run = createDriver(registered(), "ultima-un", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "40B")))->ignore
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
let pull = (run: Driver.driver) => {
  run.log(50.0, "260 104:0:0:1:0")->ignore
  run.log(100.0, "260 104:0:1:0:1")->ignore
  run
}
let forecast = (run: Driver.driver) => {
  let document =
    timelineFrame(run.session)->Option.getOrThrow->(frame => frame.TimelineState.document)
  let events = TimelinePlan.byId(document)
  run.upcoming()->Array.map(({id, remainingMs}) => (
    events->Map.get(id)->Option.map(event => event.TimelineScopes.name)->Option.getOr(""),
    remainingMs,
  ))
}
let expectWarningText = async (alert: SessionFrame.alert, text) => {
  let translator = await ContentRuntime.createI18n("en", registered().catalogs)
  [Some(alert.messageKey), alert.speechKey]->Array.forEach(key => {
    equal(
      translatedMessage(
        translator,
        key->Option.getOr(""),
        Some({language: "en", values: ?renderValues(alert)}),
      ),
      Some(text["en"]),
    )
    equal(
      translatedMessage(
        translator,
        key->Option.getOr(""),
        Some({language: "ko", values: ?renderValues(alert)}),
      ),
      Some(text["ko"]),
    )
  })
}
[
  {"atMs": 56100.0, "source": boss, "vulcanInMs": 11900.0},
  {"atMs": 65099.0, "source": boss, "vulcanInMs": 11900.0},
  {"atMs": 65100.0, "source": boss, "vulcanInMs": 1900.0},
  {"atMs": 56100.0, "source": {...boss, name: "Other Boss"}, "vulcanInMs": 10900.0},
]->Array.forEach(sample =>
  check(
    "ultima-un",
    `only uses the opening repeat in its source window (${Driver.text(
        sample["atMs"],
      )}, ${sample["source"].name})`,
    () => {
      let run = pull(driver())
      contains(forecast(run), ("Vulcan Burst", 15100.0))
      run.log(sample["atMs"], Input.action("6EEE", sample["source"], None))->ignore
      contains(forecast(run), ("Vulcan Burst", sample["vulcanInMs"]))
      equal(
        timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.timelineError),
        None,
      )
    },
  )
)

checkAsync(
  "ultima-un",
  "warns before Vulcan Burst and Homing Lasers on the opening clock",
  async () => {
    let run = pull(driver())
    let i18n = await ContentRuntime.createI18n("en", registered().catalogs)
    [
      {"leadAt": 10200.0, "severity": "info", "text": "Melee knockback"},
      {"leadAt": 22500.0, "severity": "alert", "text": "Spread--Homing Lasers"},
    ]->Array.forEach(sample => {
      let leadAt = sample["leadAt"]
      let severity = sample["severity"]
      let text = sample["text"]

      equal(run.tick(leadAt -. 1.0).alerts, [])
      let {alerts} = run.tick(leadAt)
      partial(alerts, [{"severity": severity, "dueMs": leadAt}])
      [
        alerts->Array.get(0)->Option.map(alert => alert.SessionFrame.messageKey),
        alerts->Array.get(0)->Option.flatMap(alert => alert.SessionFrame.speechKey),
      ]->Array.forEach(
        key => {
          equal(translatedMessage(i18n, key->Option.getOr(""), Some({language: "en"})), Some(text))
        },
      )
    })
  },
)

[{"atMs": 157599.0, "repeats": false}, {"atMs": 157600.0, "repeats": true}]->Array.forEach(sample =>
  check(
    "ultima-un",
    `prefers the earlier Titan Tank Purge correction until its window closes (${Driver.text(
        sample["atMs"],
      )})`,
    () => {
      let run = pull(driver())
      let {structured} = run.log(61100.0, Input.cast("6F00", boss, None, None))
      let previous =
        structured
        ->Option.map(value => value.SessionStructuredTimeline.frame->nativeTimeline)
        ->Option.map(frame => frame.TimelineState.serial)
      run.log(sample["atMs"], Input.action("6EF9", boss, None))->ignore
      contains(forecast(run), ("Homing Lasers", 3400.0))
      equal(
        timelineFrame(run.session)->Option.map(frame => frame.TimelineState.serial) != previous,
        sample["repeats"],
      )
    },
  )
)

let phaseThree = (~job=JobIds.jobIds.pld->Int.toFloat, ()) => {
  let run = pull(driver(~job, ()))
  run.log(61100.0, Input.cast("6F00", boss, None, None))->ignore
  contains(forecast(run), ("Radiant Plume", 1700.0))
  run.log(170100.0, Input.cast("6F03", boss, None, None))->ignore
  contains(forecast(run), ("Eruption x5", 2700.0))
  run
}
[
  {"titan": false, "atMs": 297399.0, "enters": true},
  {"titan": false, "atMs": 297400.0, "enters": false},
  {"titan": true, "atMs": 260099.0, "enters": true},
  {"titan": true, "atMs": 260100.0, "enters": false},
]->Array.forEach(sample => {
  let titan = sample["titan"]
  let atMs = sample["atMs"]
  let enters = sample["enters"]
  check(
    "ultima-un",
    `bounds first Ifrit entry on the observed predecessor clock (${Driver.text(atMs)})`,
    () => {
      let run = pull(driver())
      if titan {
        run.log(61100.0, Input.cast("6F00", boss, None, None))->ignore
      }
      run.log(atMs, Input.cast("6F03", boss, None, None))->ignore
      equal(
        forecast(run)->Array.some(((name, ms)) => name == "Eruption x5" && ms == 2700.0),
        enters,
      )
    },
  )
})

check(
  "ultima-un",
  "moves from the phase-three Vent sidetrack onto the early Eruption clock",
  () => {
    let run = phaseThree()
    run.log(258700.0, Input.action("6EEF", boss, None))->ignore
    contains(forecast(run), ("Viscous Aetheroplasm", 3300.0))
    contains(forecast(run), ("Homing Lasers", 10600.0))
    run.log(275200.0, Input.cast("6F03", boss, None, None))->ignore
    contains(forecast(run), ("Eruption x5", 2700.0))
    contains(forecast(run), ("Tank Purge", 17300.0))
  },
)

check(
  "ultima-un",
  "keeps the phase-three choice uncommitted when both selectors are missing",
  () => {
    let run = phaseThree()
    let original =
      timelineFrame(run.tick(258700.0))->Option.getOrThrow(~message="Missing Ultima timeline")
    equal(original.TimelineState.phaseId, Some("ifrit/opening"))
    equal(
      forecast(run),
      someArray([
        ("Radiant Plume?", 2000.0),
        ("Viscous Aetheroplasm?", 3300.0),
        ("Homing Lasers?", 10600.0),
      ]),
    )
    equal(run.tick(265299.0).alerts, [])
    partial(run.tick(265300.0).alerts, [{"messageKey": "homingLasers", "dueMs": 265300.0}])
    let afterChoice =
      timelineFrame(run.tick(273700.0))->Option.getOrThrow(~message="Missing Ultima timeline")
    equal(afterChoice.TimelineState.phaseId, Some("ifrit/opening"))
    equal(afterChoice.TimelineState.timelineError, None)
    run.log(339300.0, Input.cast("6F03", boss, None, None))->ignore
    contains(forecast(run), ("Eruption x5", 2700.0))
    contains(forecast(run), ("Tank Purge", 17300.0))
  },
)

check("ultima-un", "uses different clocks for the early Cyclone, bridge, and late Eruption", () => {
  let run = phaseThree()
  run.log(258000.0, Input.cast("6F00", boss, None, None))->ignore
  contains(forecast(run), ("Radiant Plume", 2700.0))
  contains(forecast(run), ("Crimson Cyclone", 5500.0))
  run.log(291100.0, Input.action("6EEE", boss, None))->ignore
  contains(forecast(run), ("Homing Lasers", 12000.0))
  run.log(312100.0, Input.cast("6F03", boss, None, None))->ignore
  contains(forecast(run), ("Eruption x5", 2700.0))
  contains(forecast(run), ("Tank Purge", 13300.0))
})

[
  {"step": "bridge", "cast": None, "castAtMs": None, "lasersAtMs": 319100.0},
  {
    "step": "late-cyclone",
    "cast": Some("6F00"),
    "castAtMs": Some(311000.0),
    "lasersAtMs": 345700.0,
  },
  {
    "step": "late-eruption",
    "cast": Some("6F03"),
    "castAtMs": Some(312100.0),
    "lasersAtMs": 344600.0,
  },
]->Array.forEach(sample =>
  check(
    "ultima-un",
    `warns four seconds before Homing Lasers from ${Driver.text(
        sample["step"],
      )} and follows its observed route`,
    () => {
      let run = phaseThree()
      run.log(258000.0, Input.cast("6F00", boss, None, None))->ignore
      run.log(291100.0, Input.action("6EEE", boss, None))->ignore
      switch (sample["cast"], sample["castAtMs"]) {
      | (Some(action), Some(atMs)) => run.log(atMs, Input.cast(action, boss, None, None))->ignore
      | _ => ()
      }
      equal(
        timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("ifrit/" ++ Driver.text(sample["step"])),
      )
      let cueAtMs = sample["lasersAtMs"] -. 4000.0
      run.tick(cueAtMs -. 1.0)->ignore
      contains(forecast(run), ("Homing Lasers?", 4001.0))
      partial(run.tick(cueAtMs).alerts, [{"messageKey": "homingLasers", "dueMs": cueAtMs}])
      let selection = run.log(sample["lasersAtMs"], Input.action("6EF0", boss, None))
      equal(
        timelineFrame(selection)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("ifrit/late-lasers"),
      )
      equal(selection.alerts, [])
      equal(forecast(run), someArray([("Ceruleum Vent", 5300.0), ("Viscous Aetheroplasm", 8600.0)]))
      equal(run.tick(sample["lasersAtMs"] +. 12000.0).alerts, [])
    },
  )
)

check(
  "ultima-un",
  "cancels the opening Homing Lasers preview when the observed Cyclone selects a new clock",
  () => {
    let run = phaseThree()
    run.log(258000.0, Input.cast("6F00", boss, None, None))->ignore
    equal(run.tick(265300.0).alerts, [])
    let nextCueMs = 258000.0 +. 24400.0 -. 4000.0
    partial(run.tick(nextCueMs).alerts, [{"messageKey": "homingLasers", "dueMs": nextCueMs}])
  },
)

check(
  "ultima-un",
  "opens the final schedule on the first Aetheric Boom effect during a tracked pull",
  () => {
    let run = phaseThree()
    let boomAtMs = 350000.0
    contains(
      run.log(boomAtMs -. 3200.0, Input.cast("6EF6", boss, None, None)).alerts,
      someObject({"messageKey": "boomCardinals"}),
    )
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("ifrit/opening"),
    )
    run.log(boomAtMs, Input.action("6EF6", boss, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("final/rotation"),
    )
    equal(forecast(run), someArray([("Viscous Aetheroplasm", 11300.0), ("Homing Lasers", 15600.0)]))
    partial(
      run.tick(boomAtMs +. 11600.0).alerts,
      [{"messageKey": "homingLasers", "severity": "alert"}],
    )
    run.log(boomAtMs +. 20000.0, Input.action("6EF6", boss, None))->ignore
    equal(at(forecast(run), 0), ("Viscous Aetheroplasm", 3100.0))
    run.tick(boomAtMs +. 42700.0)->ignore
    equal(at(forecast(run), 0), ("Tank Purge", 3200.0))
  },
)

[
  {
    "job": JobIds.jobIds.pld->Int.toFloat,
    "proof": "6EF2",
    "earlierPhase": false,
    "en": "Tank Cleave",
    "ko": "광역 탱버",
  },
  {
    "job": JobIds.jobIds.blu->Int.toFloat,
    "proof": "6EF6",
    "earlierPhase": false,
    "en": "Tank Cleave",
    "ko": "광역 탱버",
  },
  {
    "job": JobIds.jobIds.whm->Int.toFloat,
    "proof": "6EF1",
    "earlierPhase": true,
    "en": "Avoid Tank Cleave",
    "ko": "광역 탱버 피하기",
  },
]->Array.forEach(sample => {
  let job = sample["job"]
  let proof = sample["proof"]
  let earlierPhase = sample["earlierPhase"]
  let en = sample["en"]
  let ko = sample["ko"]
  checkAsync(
    "ultima-un",
    `anchors on the final Tank Purge after evidence ${Driver.text(proof)} (job ${Driver.text(
        job,
      )}) and announces a targetless cleave`,
    async () => {
      let run = earlierPhase ? phaseThree(~job, ()) : driver(~job, ())
      let atMs = earlierPhase ? 350000.0 : 1000.0
      run.log(atMs, Input.action(proof, boss, None))->ignore
      equal(forecast(run), [])
      run.log(atMs +. 4000.0, Input.cast("6EF9", boss, None, None))->ignore
      contains(forecast(run), ("Tank Purge", 3200.0))
      contains(forecast(run), ("Diffractive Laser", 9800.0))
      let dueMs = atMs +. 9800.0
      let {alerts} = run.tick(dueMs)
      partial(alerts, [{"severity": "info", "dueMs": dueMs}])
      await expectWarningText(at(alerts, 0), {"en": en, "ko": ko})
    },
  )
})

check("ultima-un", "forecasts the unique enrage 10.7 seconds after its observed cast", () => {
  let run = driver()
  run.log(1000.0, Input.cast("6EFB", boss, None, None))->ignore
  contains(forecast(run), ("Ultima Enrage", 10700.0))
})

[
  {"job": JobIds.jobIds.pld->Int.toFloat, "stacks": "04", "tankSwap": true},
  {"job": JobIds.jobIds.pld->Int.toFloat, "stacks": "03", "tankSwap": false},
  {"job": JobIds.jobIds.whm->Int.toFloat, "stacks": "04", "tankSwap": false},
]->Array.forEach(sample => {
  let job = sample["job"]
  let stacks = sample["stacks"]
  let tankSwap = sample["tankSwap"]
  check(
    "ultima-un",
    `pairs the Tank Purge and four-stack warnings (${Driver.text(job)}, ${Driver.text(stacks)})`,
    () => {
      let run = driver(~job, ())
      equal(
        run.log(100.0, Input.cast("6EF9", {...boss, name: "Other Boss"}, None, None)).alerts,
        [],
      )
      partial(
        run.log(200.0, Input.cast("6EF9", boss, None, None)).alerts,
        [{"messageKey": "global.bigAoe", "severity": "info", "dueMs": 200.0}],
      )
      let {alerts} = run.log(300.0, Input.gain("171", boss, other, Some(stacks), None))
      partial(
        alerts,
        tankSwap ? [{"messageKey": "global.tankSwap", "severity": "alert", "dueMs": 300.0}] : [],
      )
    },
  )
})

[
  {"label": "both target rows", "first": true, "atMs": 400.0, "localSource": marker},
  {"label": "opening row omitted", "first": false, "atMs": 100.0, "localSource": marker},
  {
    "label": "independent emitters",
    "first": true,
    "atMs": 400.0,
    "localSource": {...marker, id: "40000004"},
  },
  {"label": "at the collection deadline", "first": true, "atMs": 600.0, "localSource": marker},
]->Array.forEach(sample => {
  let first = sample["first"]
  let atMs = sample["atMs"]
  let localSource = sample["localSource"]
  let label = sample["label"]
  checkAsync(
    "ultima-un",
    `collects a local Aetheroplasm row within 500ms and consumes it before the next use (${Driver.text(
        label,
      )})`,
    async () => {
      let run = driver()
      let sequence = "00000123"
      if first {
        run.log(
          100.0,
          Input.action("6F07", marker, Some({target: other, actionSequence: sequence})),
        )->ignore
      }
      let localRow = Input.action(
        "6F07",
        localSource,
        Some({target: player, actionSequence: sequence, targetIndex: 1.0, targetCount: 2.0}),
      )
      run.tick(min(atMs, 599.0))->ignore
      run.log(atMs, localRow)->ignore
      run.tick(600.0)->ignore
      let local = run.alerts
      partial(local, [{"severity": "info", "dueMs": 600.0}])
      run.log(700.0, localRow)->ignore
      equal(run.tick(1200.0).alerts, [])
      run.log(5099.0, localRow)->ignore
      run.log(
        5100.0,
        Input.action("6F07", {...marker, id: "40000003"}, Some({target: other})),
      )->ignore
      let avoidance = run.tick(5600.0).alerts
      partial(avoidance, [{"severity": "info", "dueMs": 5600.0}])
      await expectWarningText(
        at(local, 0),
        {"en": "Homing Aetheroplasm on YOU", "ko": "에테르 폭뢰 대상자"},
      )
      await expectWarningText(
        at(avoidance, 0),
        {"en": "Avoid Homing Aetheroplasm", "ko": "에테르 폭뢰 피하기"},
      )
      equal(run.failures, [])
    },
  )
})

checkAsync(
  "ultima-un",
  "keeps the nonpersonal warning when the target is absent or arrives after the collection",
  async () => {
    let run = driver()
    run.log(100.0, Input.action("6F07", marker, Some({target: {id: "E0000000", name: ""}})))->ignore
    let {alerts} = run.tick(600.0)
    partial(alerts, [{"severity": "info", "dueMs": 600.0}])
    await expectWarningText(
      at(alerts, 0),
      {"en": "Check Homing Aetheroplasm target", "ko": "에테르 폭뢰 대상 확인"},
    )
    run.log(601.0, Input.action("6F07", marker, Some({target: player})))->ignore
    equal(run.tick(1101.0).alerts, [])
  },
)

check("ultima-un", "clears the pending Aetheroplasm warning on a wipe", () => {
  let run = driver()
  run.log(100.0, Input.action("6F07", marker, Some({target: player})))->ignore
  run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(run.tick(600.0).alerts, [])
  run.log(1000.0, Input.action("6F07", marker, Some({target: other})))->ignore
  partial(run.tick(1500.0).alerts, [{"severity": "info", "dueMs": 1500.0}])
})

checkAsync(
  "ultima-un",
  "announces the three Aetheric Boom patterns in observed cast order alongside knockback",
  async () => {
    let run = driver()
    equal(run.log(100.0, Input.cast("6EF6", {...boss, name: "Other Boss"}, None, None)).alerts, [])
    let directions = [
      {"atMs": 1000.0, "en": "Orbs: Cardinals", "ko": "구슬: 십자"},
      {
        "atMs": 30000.0,
        "en": "Orbs: Cardinals (N/S first)",
        "ko": "구슬: 십자(남/북 먼저)",
      },
      {"atMs": 60000.0, "en": "Orbs: Intercardinals", "ko": "구슬: 사각형"},
    ]->Array.map(sample => {
      let atMs = sample["atMs"]
      let en = sample["en"]
      let ko = sample["ko"]

      let {alerts} = run.log(atMs, Input.cast("6EF6", boss, None, None))
      partial(
        alerts,
        [
          someObject({"severity": "alarm", "dueMs": atMs}),
          someObject({"messageKey": "global.knockback", "severity": "alert", "dueMs": atMs}),
        ],
      )
      equal(run.log(atMs +. 5000.0, Input.action("6EF6", boss, None)).alerts, [])
      {"alert": at(alerts, 0), "en": en, "ko": ko}
    })
    let _ = await Promise.all(
      directions->Array.map(async sample => {
        let alert = sample["alert"]
        let en = sample["en"]
        let ko = sample["ko"]
        await expectWarningText(alert, {"en": en, "ko": ko})
      }),
    )
    partial(
      run.log(90000.0, Input.cast("6EF6", boss, None, None)).alerts,
      [{"messageKey": "global.knockback", "severity": "alert", "dueMs": 90000.0}],
    )
    equal(run.failures, [])
  },
)

checkAsync(
  "ultima-un",
  "starts the Aetheric Boom count at the first received cast even when a previous cast was missed",
  async () => {
    let run = driver()
    equal(run.log(1000.0, Input.action("6EF6", boss, None)).alerts, [])
    let observed = run.log(30000.0, Input.cast("6EF6", boss, None, None)).alerts
    await expectWarningText(at(observed, 0), {"en": "Orbs: Cardinals", "ko": "구슬: 십자"})
    run.log(40000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
    let afterWipe = run.log(60000.0, Input.cast("6EF6", boss, None, None)).alerts
    await expectWarningText(at(afterWipe, 0), {"en": "Orbs: Cardinals", "ko": "구슬: 십자"})
    equal(run.failures, [])
  },
)
