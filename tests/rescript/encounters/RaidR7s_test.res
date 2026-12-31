open EncounterTimelineScenario
let registration = registration("dt-raid-r7s")
let entry = registration
let player: Input.actor = {id: "10FF0001", name: "Player"}
let driver = (~job=24.0, ~language="en", ()) => {
  let run = createDriver(entry, "r7s", Some(language), None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4ED"}))->ignore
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
let boss: Input.actor = {id: "40000001", name: "Brute Abombinator"}
let cast = id => Input.cast(id, boss, None, None)
let seed = id => Input.cast("A56E", boss, Some({id, name: player.name}), None)
[("A587", "info"), ("A59E", "alert")]->Array.forEach(((id, severity)) =>
  check("r7s", `keeps ${id} raidwide severity at ${severity}`, () => {
    let run = driver()
    partial(
      run.log(100.0, cast(id)).alerts,
      [
        {
          "messageKey": "global.bigAoe",
          "speechKey": "global.bigAoe",
          "dueMs": 100.0,
          "durationMs": 3000.0,
          "severity": severity,
        },
      ],
    )
  })
)

check("r7s", "keeps Neo Bombarian Special visible with a countdown for its full cast", () => {
  let run = driver()
  partial(
    run.log(
      100.0,
      "StartsCasting 14:40000001:Brute Abombinator:A57C:Action:E0000000::12.00:0:0:0:0",
    ).alerts,
    [
      {
        "messageKey": "neo",
        "dueMs": 100.0,
        "severity": "alert",
        "durationMs": 12000.0,
        "countdownMs": 12000.0,
      },
    ],
  )
})

check("r7s", "requires four distinct Sinister Seeds targets before assigning puddles", () => {
  let run = driver()
  ["10FF0002", "10FF0002", "10FF0003", "10FF0004"]->Array.forEach(id => {
    equal(run.log(100.0, seed(id)).alerts, [])
  })
  partial(
    run.log(200.0, seed(player.id)).alerts,
    [{"messageKey": "seed", "severity": "info", "dueMs": 200.0}],
  )
  ["10FF0002", "10FF0003", "10FF0004"]->Array.forEach(id => {
    equal(run.log(1000.0, seed(id)).alerts, [])
  })
  partial(
    run.log(1100.0, seed("10FF0005")).alerts,
    [{"messageKey": "puddles", "severity": "alert", "dueMs": 1100.0}],
  )
})

["resolution", "wipe"]->Array.forEach(boundary =>
  check("r7s", `discards incomplete seed targets on ${boundary}`, () => {
    let run = driver()
    ["10FF0002", "10FF0003", "10FF0004"]->Array.forEach(
      id => {
        run.log(100.0, Input.cast("A56E", boss, Some({id, name: "Other"}), None))->ignore
      },
    )
    run.log(
      200.0,
      boundary == "resolution"
        ? Input.action("A56E", boss, None)
        : "Director 21:80034E6C:4000000F:4ED:00:00:00",
    )->ignore
    equal(
      run.log(1000.0, Input.cast("A56E", boss, Some({id: "10FF0005", name: "Other"}), None)).alerts,
      [],
    )
    partial(
      run.log(1100.0, Input.cast("A56E", boss, Some(player), None)).alerts,
      [{"messageKey": "seed", "dueMs": 1100.0}],
    )
    ["10FF0006", "10FF0007"]->Array.forEach(
      id => {
        equal(run.log(1200.0, Input.cast("A56E", boss, Some({id, name: "Other"}), None)).alerts, [])
      },
    )
  })
)

[("A59E", true), ("A5B0", false)]->Array.forEach(((anchor, warns)) =>
  check("r7s", `clears seed targets without changing Impact guidance after ${anchor}`, () => {
    let run = driver()
    run.log(0.0, Input.action(anchor, boss, None))->ignore
    ["10FF0002", "10FF0003", "10FF0004"]->Array.forEach(
      id => {
        run.log(100.0, seed(id))->ignore
      },
    )
    partial(
      run.log(8100.0, Input.action("A56E", boss, None)).alerts,
      warns ? [{"messageKey": "global.healerGroups", "severity": "alert", "dueMs": 8100.0}] : [],
    )
    equal(run.log(10000.0, seed("10FF0005")).alerts, [])
  })
)

let observeCombat = (run: Driver.driver, atMs, active, format) => {
  if format == "log" {
    run.log(atMs, `260 104:1:${active ? "1" : "0"}:1:1`)->ignore
  } else {
    run.next(
      Driver.wire({
        "kind": "overlayEvent",
        "elapsedMs": atMs,
        "payload": Driver.json({"type": "InCombat", "inACTCombat": true, "inGameCombat": active}),
      }),
    )->ignore
  }
}
["log", "overlay"]->Array.forEach(format =>
  check("r7s", `keeps the hit count unknown on an initial combat snapshot (${format})`, () => {
    let run = driver()
    observeCombat(run, 0.0, true, format)->ignore
    equal(run.upcoming(), [])
    partial(
      run.log(100.0, cast("A55B")).alerts,
      [
        {
          "messageKey": "global.aoe",
          "speechKey": "global.aoe",
          "dueMs": 100.0,
          "durationMs": 3000.0,
        },
      ],
    )
    observeCombat(run, 200.0, true, format)->ignore
    partial(run.log(300.0, cast("A55B")).alerts, [{"messageKey": "global.aoe"}])
    equal(run.log(400.0, Input.action("A56E", boss, None)).alerts, [])
  })
)

["log", "overlay"]->Array.forEach(format =>
  check("r7s", `uses a real combat entry, but not an entry from before a wipe (${format})`, () => {
    let run = driver()
    observeCombat(run, 0.0, false, format)->ignore
    observeCombat(run, 10.0, true, format)->ignore
    equal(remaining(run, "/brutal-impact-x6-105"), Some(10500.0))
    observeCombat(run, 20.0, true, format)->ignore
    partial(
      run.log(100.0, cast("A55B")).alerts,
      [{"messageKey": "brutal", "values": {"count": 6.0}}],
    )
    partial(
      run.log(200.0, cast("A55B")).alerts,
      [{"messageKey": "brutal", "values": {"count": 7.0}}],
    )
    run.log(300.0, "Director 21:80034E6C:4000000F:4ED:00:00:00")->ignore
    observeCombat(run, 400.0, true, format)->ignore
    partial(run.log(500.0, cast("A55B")).alerts, [{"messageKey": "global.aoe"}])
    observeCombat(run, 600.0, false, format)->ignore
    observeCombat(run, 700.0, true, format)->ignore
    partial(
      run.log(800.0, cast("A55B")).alerts,
      [{"messageKey": "brutal", "values": {"count": 6.0}}],
    )
  })
)

["log", "overlay"]->Array.forEach(format =>
  check("r7s", `does not infer combat entry across an observation gap (${format})`, () => {
    let run = driver()
    observeCombat(run, 0.0, false, format)->ignore
    run.next(Driver.wire({"kind": "combatStateUnavailable", "elapsedMs": 50.0}))->ignore
    observeCombat(run, 100.0, true, format)->ignore
    equal(run.upcoming(), [])
    partial(run.log(200.0, cast("A55B")).alerts, [{"messageKey": "global.aoe"}])
    observeCombat(run, 300.0, false, format)->ignore
    observeCombat(run, 400.0, true, format)->ignore
    run.next(Driver.wire({"kind": "combatStateUnavailable", "elapsedMs": 450.0}))->ignore
    observeCombat(run, 500.0, true, format)->ignore
    partial(run.log(600.0, cast("A55B")).alerts, [{"messageKey": "global.aoe"}])
  })
)

[(19.0, "smashTank", "In"), (24.0, "smashParty", "Out")]->Array.forEach(((job, messageKey, move)) =>
  check("r7s", `uses stored Stoneringer and job ${Driver.text(job)} for Smash`, () => {
    let run = driver(~job, ())
    partial(run.log(100.0, cast("A55D")).alerts, [{"messageKey": "moveOut", "durationMs": 11500.0}])
    partial(
      run.log(200.0, cast("A55F")).alerts,
      [{"messageKey": messageKey, "values": {"stone": "Out", "move": move}, "durationMs": 3500.0}],
    )
    partial(
      run.log(300.0, cast("A55F")).alerts,
      [{"messageKey": messageKey, "values": {"stone": "Unknown", "move": move}}],
    )
  })
)

check("r7s", "consumes the paired weapons and changes the follow-up after the first pair", () => {
  let run = driver()
  run.log(0.0, Input.action("A59E", boss, None))->ignore
  run.log(100.0, cast("A5A0"))->ignore
  partial(run.log(200.0, cast("A5A3")).alerts, [{"messageKey": "wallOut.raidwide.right"}])
  partial(run.log(300.0, cast("A5A5")).alerts, [{"messageKey": "wallIn.spread"}])
  run.log(400.0, cast("A5A1"))->ignore
  run.log(450.0, cast("A90A"))->ignore
  partial(run.log(500.0, cast("A5A5")).alerts, [{"messageKey": "wallIn.lariat.right"}])
  partial(run.log(600.0, cast("A5A3")).alerts, [{"messageKey": "wallOut"}])
})

[
  ("A5B0", "spore-sac-cast-4816", 5100.0),
  ("A90A", "strange-seeds-seeds-drop-5857", 6100.0),
]->Array.forEach(((id, next, delay)) =>
  check("r7s", `recovers later weapons from ${id} without counting previous pairs`, () => {
    let run = driver()
    run.log(100.0, cast("A5A0"))->ignore
    run.log(150.0, Input.action(id, boss, None))->ignore
    equal(remaining(run, `/${next}`), Some(delay))
    partial(
      run.log(200.0, cast("A5A3")).alerts,
      [{"messageKey": "wallOut.lariat.right", "dueMs": 200.0, "durationMs": 3000.0}],
    )
    partial(run.log(300.0, cast("A5A5")).alerts, [{"messageKey": "wallIn"}])
    partial(
      run.log(400.0, cast("A55B")).alerts,
      [{"messageKey": "brutal", "values": {"count": 8.0}}],
    )
  })
)

check(
  "r7s",
  "preserves known weapon directions without assuming the first pair on a cut start",
  () => {
    let run = driver()
    run.log(100.0, cast("A5A1"))->ignore
    partial(run.log(200.0, cast("A5A5")).alerts, [{"messageKey": "wallIn.lariat.right"}])
    partial(run.log(300.0, cast("A5A3")).alerts, [{"messageKey": "wallOut"}])
  },
)

check(
  "r7s",
  "also establishes later weapons from a completed pair without any phase anchor",
  () => {
    let run = driver()
    run.log(100.0, cast("A5A0"))->ignore
    run.log(200.0, cast("A5A3"))->ignore
    run.log(300.0, cast("A5A1"))->ignore
    run.log(350.0, Input.action("A57C", boss, None))->ignore
    partial(run.log(400.0, cast("A5A5")).alerts, [{"messageKey": "wallIn.lariat.right"}])
    partial(run.log(500.0, cast("A5A3")).alerts, [{"messageKey": "wallOut"}])
  },
)

check("r7s", "does not confuse missing weapons with an observed second swing", () => {
  let run = driver()
  run.log(100.0, Input.action("A59E", boss, None))->ignore
  partial(run.log(200.0, cast("A5A5")).alerts, [{"messageKey": "wallIn"}])
})

check(
  "r7s",
  "does not regress later weapons on an old recovery action and forgets them on wipe",
  () => {
    let run = driver()
    run.log(100.0, cast("A5B0"))->ignore
    run.log(200.0, Input.action("A57C", boss, None))->ignore
    run.log(300.0, cast("A5A0"))->ignore
    partial(run.log(400.0, cast("A5A3")).alerts, [{"messageKey": "wallOut.lariat.right"}])
    run.log(500.0, "Director 21:80034E6C:4000000F:4ED:00:00:00")->ignore
    partial(run.log(600.0, cast("A5A3")).alerts, [{"messageKey": "wallOut"}])
  },
)

[
  ("en", "A57C", "grappling-ivy-1586", 10600.0, 7.0),
  ("ko", "A57C", "grappling-ivy-1586", 10600.0, 7.0),
  ("en", "A59E", "brutal-impact-x7-3815", 29400.0, 7.0),
  ("ko", "A59E", "brutal-impact-x7-3815", 29400.0, 7.0),
  ("en", "A5B0", "spore-sac-cast-4816", 5100.0, 8.0),
  ("ko", "A5B0", "spore-sac-cast-4816", 5100.0, 8.0),
  ("en", "A90A", "strange-seeds-seeds-drop-5857", 6100.0, 8.0),
  ("ko", "A90A", "strange-seeds-seeds-drop-5857", 6100.0, 8.0),
]->Array.forEach(((language, id, next, delay, count)) =>
  checkAsync(
    "r7s",
    `restores ${language} forecasts and subsequent hit-count guidance after ${id}`,
    async () => {
      let run = driver(~job=24.0, ~language, ())
      let source: Input.actor = {
        ...boss,
        name: language == "en" ? boss.name : "브루트 어보미네이터",
      }
      run.log(100.0, Input.action(id, source, None))->ignore
      equal(remaining(run, `/${next}`), Some(delay))
      partial(
        run.log(200.0, Input.cast("A55B", source, None, None)).alerts,
        [
          {
            "messageKey": "brutal",
            "speechKey": "brutal",
            "values": {"count": count},
            "dueMs": 200.0,
            "durationMs": 3000.0,
            "severity": "info",
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(
        translatedMessage(
          i18n,
          "brutal",
          Some({language, values: dict{"count": ContentRuntime.Number(count)}}),
        ),
        Some(
          language == "en" ? `AoE x${Driver.text(count)}` : `전체 공격 x${Driver.text(count)}`,
        ),
      )
      run.log(300.0, "Director 21:80034E6C:4000000F:4ED:00:00:00")->ignore
      equal(run.upcoming(), [])
      partial(
        run.log(400.0, Input.cast("A55B", source, None, None)).alerts,
        [{"messageKey": "global.aoe"}],
      )
      equal(run.failures, [])
    },
  )
)

check("r7s", "establishes the first pair from a cast when its recovery action was missed", () => {
  let run = driver()
  run.log(100.0, cast("A59E"))->ignore
  run.log(200.0, cast("A5A1"))->ignore
  partial(run.log(300.0, cast("A5A5")).alerts, [{"messageKey": "wallIn.raidwide.right"}])
})

check("r7s", "recovers from Korean late-phase actions without rewinding on earlier anchors", () => {
  let run = driver()
  let source: Input.actor = {...boss, name: "브루트 어보미네이터"}
  run.log(100.0, Input.action("A90A", source, None))->ignore
  let before = run.upcoming()
  equal(
    before
    ->Array.find(row => row.id->String.endsWith("/strange-seeds-seeds-drop-5857"))
    ->Option.map(row => row.remainingMs),
    Some(6100.0),
  )
  run.log(100.0, Input.action("A5B0", source, None))->ignore
  equal(run.upcoming(), before)
  run.log(200.0, Input.cast("A5A1", source, None, None))->ignore
  partial(
    run.log(300.0, Input.cast("A5A5", source, None, None)).alerts,
    [{"messageKey": "wallIn.lariat.right"}],
  )
})

check("r7s", "a late Impact target cannot discard the next seed assignments", () => {
  let run = driver()
  let impact = Input.action("A56E", boss, None)
  run.log(100.0, impact)->ignore
  run.log(2000.0, seed("10FF0002"))->ignore
  run.log(2100.0, impact)->ignore
  run.log(2200.0, seed("10FF0003"))->ignore
  run.log(2300.0, seed("10FF0004"))->ignore
  partial(run.log(2400.0, seed("10FF0005")).alerts, [{"messageKey": "puddles"}])
})

check("r7s", "counts only distinct players for Sinister Seeds", () => {
  let run = driver()
  ["10FF0002", "10FF0003", "10FF0004", "E0000000", boss.id]->Array.forEach(id =>
    equal(run.log(100.0, seed(id)).alerts, [])
  )
  partial(run.log(110.0, seed("10FF0005")).alerts, [{"messageKey": "puddles"}])
})

check("r7s", "does not assign puddles before player identity is known", () => {
  let run = createDriver(entry, "r7s", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4ED")))->ignore
  ["10FF0002", "10FF0003", "10FF0004", "10FF0005"]->Array.forEach(id =>
    equal(run.log(100.0, seed(id)).alerts, [])
  )
})

check("r7s", "paired weapons clear a stored single Stoneringer before Smash", () => {
  let run = driver(~job=19.0, ())
  run.log(100.0, cast("A55D"))->ignore
  run.log(200.0, cast("A5A0"))->ignore
  run.log(300.0, cast("A5A3"))->ignore
  partial(
    run.log(400.0, cast("A55F")).alerts,
    [{"messageKey": "smashTank", "values": {"stone": "Unknown"}}],
  )
})
