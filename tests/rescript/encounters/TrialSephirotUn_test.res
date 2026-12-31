open EncounterTimelineScenario
let sephirot: Input.actor = {id: "40000001", name: "Sephirot"}
let storm: Input.actor = {id: "40000002", name: "Storm of Words"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let another: Input.actor = {id: "10000003", name: "Another"}
let pull = "260 104:0:1:0:1"
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let registered = () => {
  let registration = registration("ew-trial-sephirot-un")

  registration
}
let driver = (~job=JobIds.jobIds.drg->Int.toFloat, ()) => {
  let registration = registered()
  let run = createDriver(registration, "sephirot-un", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "442")))->ignore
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
let marker = (id, target: Input.actor) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
let loseForce = (effect, target: Input.actor) => {
  `StatusRemove 1E:${effect}:Effect:0.00:${Driver.text(sephirot.id)}:${Driver.text(
      sephirot.name,
    )}:${Driver.text(target.id)}:${Driver.text(target.name)}:00:50000:50000`
}
let eventNames = (run: Driver.driver) => {
  let document =
    timelineFrame(run.session)->Option.getOrThrow->(frame => frame.TimelineState.document)
  let events = TimelinePlan.byId(document)
  run.upcoming()->Array.map(({id, remainingMs}) =>
    {
      "name": events->Map.get(id)->Option.map(event => event.TimelineScopes.name),
      "remainingMs": remainingMs,
    }
  )
}
[
  (Input.cast("7694", sephirot, Some(player), None), "global.tankBusterOnYou", "alert"),
  (Input.cast("7696", sephirot, None, None), "global.getBehind", "alert"),
  (Input.cast("769F", sephirot, None, None), "global.spread", "info"),
  (Input.cast("76AF", sephirot, None, None), "global.knockback", "alert"),
  (Input.cast("7680", storm, None, None), "killStorm", "alarm"),
  (marker("003E", other), "global.stackMarker", "alert"),
]->Array.forEach(((line, messageKey, severity)) =>
  check("sephirot-un", `preserves the direct warning for ${Driver.text(line)}`, () => {
    partial(
      driver().log(500.0, line).alerts,
      [{"messageKey": messageKey, "severity": severity, "dueMs": 500.0}],
    )
  })
)

checkAsync(
  "sephirot-un",
  "starts the opening on combat and keeps the original early warning offsets",
  async () => {
    let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ())
    run.log(100.0, pull)->ignore
    equal(at(eventNames(run), 0), {"name": "Triple Trial", "remainingMs": 7100.0})
    equal(run.tick(3199.0).alerts, [])
    let tripleTrial = run.tick(3200.0).alerts
    partial(
      tripleTrial,
      [
        {
          "messageKey": "global.tankCleaveCue",
          "speechKey": "global.tankCleaveCue",
          "severity": "info",
          "dueMs": 3200.0,
          "values": {"cue": "tankCleave"},
        },
      ],
    )
    let translator = await ContentRuntime.createI18n("en", registered().catalogs)
    [
      tripleTrial->Array.get(0)->Option.map(alert => alert.SessionFrame.messageKey),
      tripleTrial->Array.get(0)->Option.flatMap(alert => alert.SessionFrame.speechKey),
    ]->Array.forEach(key => {
      [("en", "Tank Cleave"), ("ko", "광역 탱버")]->Array.forEach(
        ((language, text)) => {
          equal(
            translatedMessage(
              translator,
              key->Option.getOr(""),
              Some({language, values: ?alertValues(tripleTrial->Array.get(0))}),
            ),
            Some(text),
          )
        },
      )
    })
    equal(run.tick(7299.0).alerts, [])
    partial(
      run.tick(7300.0).alerts,
      [{"messageKey": "global.aoe", "severity": "info", "dueMs": 7300.0}],
    )
  },
)

check(
  "sephirot-un",
  "corrects the active opening clock from a surviving Triple Trial line 22",
  () => {
    let run = driver()
    run.log(0.0, pull)->ignore
    run.log(
      4000.0,
      Input.action("7693", sephirot, Some({targetIndex: 1.0, targetCount: 3.0})),
    )->ignore
    contains(eventNames(run), {"name": "Tiferet", "remainingMs": 4100.0})
  },
)

check("sephirot-un", "cannot infer which Triple Trial was observed without the pull clock", () => {
  let run = driver()
  run.log(21600.0, Input.action("7693", sephirot, None))->ignore
  equal(run.upcoming(), [])
})

type chesedCase = {hitAt: float, loops: bool}
(
  [
    {hitAt: 155699.0, loops: false},
    {hitAt: 155700.0, loops: true},
    {hitAt: 191999.0, loops: true},
    {hitAt: 192000.0, loops: false},
  ]: array<chesedCase>
)->Array.forEach(({hitAt, loops}) =>
  check("sephirot-un", `applies the Chesed repeat window at ${Driver.text(hitAt)} ms`, () => {
    let run = driver()
    run.log(0.0, pull)->ignore
    run.log(hitAt, Input.action("7694", sephirot, None))->ignore
    equal(
      eventNames(run)->Array.some(
        row => row["name"] == Some("Chesed") && row["remainingMs"] == 76300.0,
      ),
      loops,
    )
  })
)

check(
  "sephirot-un",
  "keeps the tail if Chesed's repeat hit is missed and stops it when Sephirot disappears",
  () => {
    let run = driver()
    run.log(0.0, pull)->ignore
    run.tick(172000.0)->ignore
    equal(
      eventNames(run)->Array.slice(~start=0, ~end=2),
      [{"name": "Chesed", "remainingMs": 0.0}, {"name": "Triple Trial", "remainingMs": 2200.0}],
    )
    run.log(173000.0, Input.nameToggle(sephirot, "00"))->ignore
    equal(run.upcoming(), [])
    equal(run.tick(210000.0).alerts, [])
  },
)

[true, false]->Array.forEach(hide =>
  check(
    "sephirot-un",
    `enters the last phase from Ein Sof Ohr with hide observed: ${Driver.text(hide)}`,
    () => {
      let run = driver()
      run.log(0.0, pull)->ignore
      if hide {
        run.log(20000.0, Input.nameToggle(sephirot, "00"))->ignore
      }
      run.log(40000.0, Input.action("769E", sephirot, None))->ignore
      contains(eventNames(run), {"name": "Yesod", "remainingMs": 13200.0})
      equal(run.tick(47199.0).alerts, [])
      partial(run.tick(47200.0).alerts, [{"messageKey": "baitYesod", "dueMs": 47200.0}])
      equal(
        run.tick(135299.0).alerts->Array.some(({messageKey}) => messageKey == "baitYesodInside"),
        false,
      )
      partial(run.tick(135300.0).alerts, [{"messageKey": "baitYesodInside", "dueMs": 135300.0}])
      partial(run.tick(163700.0).alerts, [{"messageKey": "baitYesod", "dueMs": 163700.0}])
    },
  )
)

check(
  "sephirot-un",
  "keeps Fiendish Rage's own tank, group, and final-phase decisions separate",
  () => {
    let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ())
    run.log(100.0, Input.action("368", sephirot, Some({target: player})))->ignore
    partial(run.log(38300.0, marker("0048", other)).alerts, [{"messageKey": "dontStack"}])
    equal(run.log(42000.0, marker("0048", another)).alerts, [])
    run.log(114500.0, Input.action("368", sephirot, Some({target: other})))->ignore
    partial(run.log(114600.0, marker("0048", player)).alerts, [{"messageKey": "groupStacks"}])
    run.log(130000.0, Input.action("769E", sephirot, None))->ignore
    equal(run.log(130100.0, marker("0048", other)).alerts, [])
  },
)

[
  {"postSwapAuto": false, "warning": "checkStack"},
  {"postSwapAuto": true, "warning": "dontStack"},
]->Array.forEach(sample => {
  let postSwapAuto = sample["postSwapAuto"]
  let warning = sample["warning"]
  check(
    "sephirot-un",
    `requires a new auto-attack to identify the tank after a conflicting Chesed (${Driver.text(
        postSwapAuto,
      )})`,
    () => {
      let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ())
      run.log(95600.0, Input.action("368", sephirot, Some({target: other})))->ignore
      run.log(95700.0, Input.cast("7694", sephirot, Some(player), None))->ignore
      if postSwapAuto {
        run.log(110000.0, Input.action("368", sephirot, Some({target: player})))->ignore
      }
      partial(
        run.log(114600.0, marker("0048", other)).alerts,
        [{"messageKey": warning, "severity": "alert"}],
      )
    },
  )
})

[
  {"color": "3ED", "first": "global.goLeft", "second": "global.goRight"},
  {"color": "3EE", "first": "global.goRight", "second": "global.goLeft"},
]->Array.forEach(sample => {
  let color = sample["color"]
  let first = sample["first"]
  let second = sample["second"]
  check("sephirot-un", `uses only the current personal Force color (${Driver.text(color)})`, () => {
    let run = driver()
    run.log(100.0, Input.gain(color, sephirot, player, Some("00"), Some(2.0)))->ignore
    run.log(200.0, loseForce(color, other))->ignore
    partial(
      run.log(300.0, Input.cast("76A5", sephirot, None, None)).alerts,
      [{"messageKey": first}],
    )
    partial(
      run.log(2099.0, Input.cast("76A6", sephirot, None, None)).alerts,
      [{"messageKey": second}],
    )
    partial(
      run.log(2100.0, Input.cast("76A6", sephirot, None, None)).alerts,
      [{"messageKey": "global.aoe", "severity": "alert"}],
    )
  })
})

check(
  "sephirot-un",
  "returns to the ordinary raidwide warning after the player's Force is lost",
  () => {
    let run = driver()
    run.log(100.0, Input.gain("3ED", sephirot, player, None, None))->ignore
    run.log(200.0, loseForce("3ED", player))->ignore
    partial(
      run.log(300.0, Input.cast("76A5", sephirot, None, None)).alerts,
      [{"messageKey": "global.aoe", "severity": "alert"}],
    )
  },
)

[
  {"job": JobIds.jobIds.pld->Int.toFloat, "tower": "getTower"},
  {"job": JobIds.jobIds.drg->Int.toFloat, "tower": "avoidTower"},
  {"job": 0.0, "tower": "checkTower"},
]->Array.forEach(sample => {
  let job = sample["job"]
  let tower = sample["tower"]
  check(
    "sephirot-un",
    `uses the ordinary unmarked instructions for job ${Driver.text(job)}`,
    () => {
      let run = driver(~job, ())
      partial(
        run.log(100.0, Input.cast("76A5", sephirot, None, None)).alerts,
        [{"messageKey": "global.aoe", "severity": "alert"}],
      )
      partial(
        run.log(200.0, Input.action("76A2", sephirot, None)).alerts,
        [{"messageKey": tower, "severity": "alert"}],
      )
      let tether = `Tether 23:${Driver.text(sephirot.id)}:${Driver.text(
          sephirot.name,
        )}:${Driver.text(other.id)}:${Driver.text(other.name)}:0000:0000:0030:00000000:0000:0000`
      partial(run.log(300.0, tether).alerts, [{"messageKey": "tetherMight", "severity": "alert"}])
    },
  )
})

check(
  "sephirot-un",
  "takes tower and tether instructions from the same current Force evidence",
  () => {
    let run = driver()
    run.log(100.0, Input.gain("3EE", sephirot, player, None, None))->ignore
    let tower = (sequence, index) =>
      Input.action(
        "76A2",
        sephirot,
        Some(
          index == 0.0
            ? {actionSequence: sequence}
            : {actionSequence: sequence, targetIndex: index, targetCount: 3.0},
        ),
      )
    partial(run.log(200.0, tower("123", 1.0)).alerts, [{"messageKey": "avoidTower"}])
    partial(run.log(201.0, tower("124", 0.0)).alerts, [{"messageKey": "avoidTower"}])
    equal(run.log(202.0, tower("123", 2.0)).alerts, [])
    let tether = `Tether 23:${Driver.text(sephirot.id)}:${Driver.text(sephirot.name)}:${Driver.text(
        other.id,
      )}:${Driver.text(other.name)}:0000:0000:0030:00000000:0000:0000`
    partial(run.log(300.0, tether).alerts, [{"messageKey": "tetherMagic"}])
    equal(run.log(400.0, tether).alerts, [])
    run.log(30600.0, Input.gain("3ED", sephirot, player, None, None))->ignore
    partial(run.log(30700.0, tower("125", 0.0)).alerts, [{"messageKey": "getTower"}])
    partial(run.log(30800.0, tether).alerts, [{"messageKey": "tetherMight"}])
  },
)

check(
  "sephirot-un",
  "collects Earth Shaker markers for 500 ms and does not carry a personal marker into a later set",
  () => {
    let run = driver()
    run.log(100.0, marker("0028", other))->ignore
    run.log(450.0, marker("0028", player))->ignore
    equal(run.tick(599.0).alerts, [])
    partial(
      run.tick(600.0).alerts,
      [{"messageKey": "shakerTarget", "severity": "alert", "dueMs": 600.0}],
    )
    run.log(50300.0, marker("0028", another))->ignore
    run.log(50700.0, marker("0028", other))->ignore
    partial(
      run.tick(50800.0).alerts,
      [{"messageKey": "shakerAvoid", "severity": "alert", "dueMs": 50800.0}],
    )
  },
)

check(
  "sephirot-un",
  "uses a neutral Earth Shaker warning when the received marker has no target identity",
  () => {
    let run = driver()
    run.log(100.0, marker("0028", {id: "E0000000", name: ""}))->ignore
    partial(
      run.tick(600.0).alerts,
      [{"messageKey": "checkShaker", "severity": "alert", "dueMs": 600.0}],
    )
  },
)

check("sephirot-un", "cancels a scheduled Earth Shaker warning on wipe", () => {
  let run = driver()
  run.log(0.0, pull)->ignore
  run.log(40000.0, Input.action("769E", sephirot, None))->ignore
  run.log(40050.0, marker("0028", player))->ignore
  run.log(40100.0, wipe)->ignore
  equal(run.tick(40550.0).alerts, [])
})

let sides = Input.cast("76A5", sephirot, None, None)
let forceGain = (effect, target) => Input.gain(effect, sephirot, target, Some("00"), Some(60.0))

check("sephirot-un", "losing the newest Force does not restore the older color", () => {
  let run = driver()
  run.log(100.0, forceGain("3ED", player))->ignore
  run.log(200.0, forceGain("3EE", player))->ignore
  run.log(250.0, forceGain("3ED", other))->ignore
  partial(run.log(300.0, sides).alerts, [{"messageKey": "global.goRight"}])
  run.log(400.0, loseForce("3EE", player))->ignore
  partial(run.log(500.0, sides).alerts, [{"messageKey": "global.aoe"}])
})

check("sephirot-un", "a wipe retires Force even without a removal", () => {
  let run = driver()
  run.log(100.0, pull)->ignore
  run.log(200.0, forceGain("3ED", player))->ignore
  partial(run.log(300.0, sides).alerts, [{"messageKey": "global.goLeft"}])
  run.log(400.0, wipe)->ignore
  run.log(500.0, pull)->ignore
  partial(run.log(600.0, sides).alerts, [{"messageKey": "global.aoe"}])
})

check("sephirot-un", "Force must be gained while the player is known", () => {
  let run = createDriver(registered(), "sephirot-un", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "442")))->ignore
  run.log(100.0, forceGain("3ED", player))->ignore
  run.log(200.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  partial(run.log(300.0, sides).alerts, [{"messageKey": "global.aoe"}])
  run.log(400.0, forceGain("3EE", player))->ignore
  run.log(500.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  partial(run.log(600.0, sides).alerts, [{"messageKey": "global.goRight"}])
  run.log(700.0, "ChangePrimaryPlayer 02:10000002:Other")->ignore
  run.log(800.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  partial(run.log(900.0, sides).alerts, [{"messageKey": "global.aoe"}])
})
