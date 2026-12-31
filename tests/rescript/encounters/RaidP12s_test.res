open EncounterTimelineScenario
let athena: Input.actor = {id: "40000001", name: "Athena"}
let pallas: Input.actor = {id: "40000002", name: "Pallas Athena"}
let anthropos: Input.actor = {id: "40000003", name: "Anthropos"}
let clone: Input.actor = {id: "40000004", name: "Hemitheos"}
let player: Input.actor = {id: "10000001", name: "Player"}
let buddy: Input.actor = {id: "10000002", name: "Buddy"}
let registered = registration("ew-raid-p12s")
let setup = (~options=dict{}, ()) => {
  let run = createDriver(registered, "p12s", Some("en"), Some(options))
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "482", "elapsedMs": 0.0}))->ignore
  run.log(
    1.0,
    `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
  )->ignore
  run
}
let mark = (id, ~target=player, ()) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
let castAt = (ability, actor: Input.actor, x, y) => {
  `StartsCasting 14:${Driver.text(actor.id)}:${Driver.text(
      actor.name,
    )}:${ability}:Action:E0000000::1.5:${Driver.text(x)}:${Driver.text(y)}:0:0`
}
let add = (id, npcBaseId, npcNameId, x, y) => {
  `AddCombatant 03:${id}:Actor:00:5A:0000:00::${npcNameId}:${npcBaseId}:100:100:0:0:0:0:${Driver.text(
      x,
    )}:${Driver.text(y)}:0:0`
}
let tether = (id, from: Input.actor, to: Input.actor) => {
  `Tether 23:${Driver.text(from.id)}:${Driver.text(from.name)}:${Driver.text(to.id)}:${Driver.text(
      to.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
check("p12s", "a duplicate wing hit cannot advance a fresh wing sequence", () => {
  let run = setup()
  let first = Input.cast("82E8", athena, None, None)
  let hit = Input.action(
    "82E8",
    athena,
    Some({actionSequence: "BB", targetIndex: 1.0, targetCount: 8.0}),
  )
  run.log(100.0, first)->ignore
  run.log(150.0, mark("01A9", ~target=athena, ()))->ignore
  run.log(7200.0, hit)->ignore
  run.log(95000.0, first)->ignore
  run.log(95100.0, mark("01A7", ~target=athena, ()))->ignore
  equal(run.log(95200.0, hit).alerts, [])
  partial(
    run.log(102100.0, Input.action("82E8", athena, None)).alerts,
    [{"messageKey": "wingMove.swap"}],
  )
})

check("p12s", "uses the anchored wing sides and the first surviving row of each wing hit", () => {
  let run = setup()
  partial(
    run.log(100.0, Input.cast("82E8", athena, None, None)).alerts,
    [{"messageKey": "wingSide.right"}],
  )
  run.log(150.0, mark("01A9", ~target=athena, ()))->ignore
  run.log(200.0, mark("01A7", ~target=athena, ()))->ignore
  partial(
    run.log(250.0, mark("01B2", ~target=athena, ())).alerts,
    [{"messageKey": "wingAll", "values": {"first": "right", "second": "swap", "third": "stay"}}],
  )
  let secondRow: Input.aim = {
    actionSequence: "800000FF",
    target: buddy,
    targetIndex: 1.0,
    targetCount: 2.0,
  }
  partial(
    run.log(7200.0, Input.action("82E8", athena, Some(secondRow))).alerts,
    [{"messageKey": "wingMove.swap"}],
  )
  equal(
    run.log(
      7201.0,
      Input.action("82E8", athena, Some({actionSequence: ?secondRow.actionSequence})),
    ).alerts,
    [],
  )
  partial(
    run.log(10200.0, Input.action("82EA", athena, None)).alerts,
    [{"messageKey": "wingMove.stay"}],
  )
  equal(run.failures, [])
})

[
  ("first on me", Some(player), false),
  ("first on other", Some(({id: "10000003", name: "Other"}: Input.actor)), true),
  ("missing first", None, false),
]->Array.forEach(((name, first, swap)) =>
  check("p12s", `resolves the second Glaukopis hit (${Driver.text(name)})`, () => {
    let run = setup()
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "playerId": player.id,
        "job": JobIds.jobIds.pld->Int.toFloat,
        "elapsedMs": 2.0,
      }),
    )->ignore
    partial(
      run.log(94000.0, Input.cast("82FC", athena, Some(player), None)).alerts,
      [{"messageKey": "global.tankCleaveOnYou"}],
    )
    let action: Input.aim = {actionSequence: "B000062A", targetCount: 2.0}
    if first != None {
      run.log(
        100000.0,
        Input.action("82FD", athena, Some({...action, targetIndex: 0.0, target: ?first})),
      )->ignore
    }
    [100000.0, 100001.0]->Array.forEach(
      elapsedMs => {
        run.log(
          elapsedMs,
          Input.action("82FD", athena, Some({...action, targetIndex: 1.0, target: buddy})),
        )->ignore
      },
    )
    equal(run.tick(100099.0).alerts, [])
    partial(run.tick(100100.0).alerts, swap ? [{"messageKey": "global.tankSwap"}] : [])
    equal(run.failures, [])
  })
)

let startGlaukopis = () => {
  let run = setup()
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "playerId": player.id,
      "job": JobIds.jobIds.pld->Int.toFloat,
      "elapsedMs": 2.0,
    }),
  )->ignore
  run.log(94000.0, Input.cast("82FC", athena, Some(player), None))->ignore
  run
}

check("p12s", "proves a swap from a complete single-target Glaukopis hit", () => {
  let run = startGlaukopis()
  run.log(100000.0, Input.action("82FD", athena, Some({target: buddy})))->ignore
  partial(run.tick(100100.0).alerts, [{"messageKey": "global.tankSwap"}])
})

let secondCleave = (actionSequence, target, targetIndex, targetCount) =>
  Input.action("82FD", athena, Some({actionSequence, target, targetIndex, targetCount}))

let otherTank: Input.actor = {id: "10000003", name: "Other"}
[
  ("conflicting totals", secondCleave("A1", otherTank, 1.0, 2.0)),
  ("out-of-range index", secondCleave("A1", otherTank, 1.0, 1.0)),
  ("conflicting victims for one index", secondCleave("A1", otherTank, 0.0, 1.0)),
]->Array.forEach(((reason, conflict)) =>
  check("p12s", "withholds Glaukopis swap on " ++ reason, () => {
    let run = startGlaukopis()
    run.log(100000.0, secondCleave("A1", buddy, 0.0, 1.0))->ignore
    run.log(100020.0, conflict)->ignore
    equal(run.tick(100100.0).alerts, [])
    partial(run.session.sharedState, {"glaukopis": Null.null})
  })
)

check("p12s", "a delayed Glaukopis target cannot consume the next cast", () => {
  let run = startGlaukopis()
  let old = secondCleave("B1", buddy, 0.0, 1.0)
  run.log(100000.0, old)->ignore
  partial(run.tick(100100.0).alerts, [{"messageKey": "global.tankSwap"}])
  run.log(120000.0, Input.cast("82FC", athena, Some(player), None))->ignore
  run.log(120010.0, old)->ignore
  equal(run.tick(120110.0).alerts, [])
  run.log(126000.0, secondCleave("B2", buddy, 1.0, 2.0))->ignore
  run.log(126025.0, old)->ignore
  run.log(126050.0, secondCleave("B2", otherTank, 0.0, 2.0))->ignore
  partial(run.tick(126100.0).alerts, [{"messageKey": "global.tankSwap"}])
})

check("p12s", "a new cast cancels the old swap without suppressing its own second hit", () => {
  let run = startGlaukopis()
  run.log(100000.0, secondCleave("C1", buddy, 0.0, 1.0))->ignore
  run.log(100030.0, Input.cast("82FC", athena, Some(player), None))->ignore
  run.log(100050.0, secondCleave("C2", buddy, 0.0, 1.0))->ignore
  equal(run.tick(100100.0).alerts, [])
  partial(run.tick(100150.0).alerts, [{"messageKey": "global.tankSwap"}])
})

check(
  "p12s",
  "follows the first and second Gaiaochos geometry and consumes each Ultima Blow group",
  () => {
    let run = setup()
    run.log(100.0, Input.cast("8326", pallas, None, None))->ignore
    partial(
      run.log(150.0, Input.cast("832F", pallas, None, None)).alerts,
      [{"messageKey": "stackForTethers", "severity": "info"}],
    )
    run.log(200.0, castAt("8330", clone, 100.0, 80.0))->ignore
    run.log(300.0, castAt("8330", {...clone, id: "40000005"}, 110.0, 80.0))->ignore
    partial(
      run.log(400.0, castAt("8330", {...clone, id: "40000006"}, 110.0, 90.0)).alerts,
      [{"messageKey": "raySafe", "values": {"first": "NW", "second": "SE"}}],
    )
    partial(
      run.log(500.0, Input.cast("8329", pallas, None, None)).alerts,
      [{"messageKey": "vertical"}],
    )
    run.log(800.0, Input.cast("8326", pallas, None, None))->ignore
    equal(run.log(900.0, Input.cast("832B", pallas, None, None)).alerts, [])
    partial(
      run.log(1000.0, tether("0009", buddy, player)).alerts,
      [
        {
          "messageKey": "breakTetherGeocentrism",
          "values": {"geocentrism": "horizontal", "partner": "Buddy"},
        },
      ],
    )
    run.log(2000.0, tether("0001", clone, buddy))->ignore
    run.log(2100.0, tether("0001", anthropos, player))->ignore
    partial(run.tick(2500.0).alerts, [{"messageKey": "stretchTether", "severity": "info"}])
    run.log(8000.0, tether("0001", clone, buddy))->ignore
    partial(run.tick(8500.0).alerts, [{"messageKey": "blockTether"}])
    equal(run.failures, [])
  },
)

check("p12s", "resolves one Superchain opening from the three expected spawn types", () => {
  let run = setup()
  run.log(100.0, Input.cast("82DA", athena, None, None))->ignore
  run.log(200.0, add("40000010", "16178", "12377", 100.0, 98.0))->ignore
  run.log(201.0, add("40000011", "16179", "12377", 102.0, 98.0))->ignore
  partial(
    run.log(202.0, add("40000012", "16176", "12377", 110.0, 90.0)).alerts,
    [
      {
        "messageKey": "chainOneFirst",
        "values": {"direction": "NE", "proximity": "in", "party": "protean"},
      },
    ],
  )
  equal(run.failures, [])
})

[
  (false, "classicalFirst", 12000.0, "northRow", "S"),
  (true, "classicalFinal", 7000.0, "middleRow", "N"),
]->Array.forEach(((noFlip, key, durationMs, row, lean)) =>
  check(
    "p12s",
    `uses the Classical assignment after 8.5 seconds (no flip: ${Driver.text(noFlip)})`,
    () => {
      let run = setup(
        ~options=dict{
          "ew-raid-p12s.classicalConceptsPairOrder": "xsct",
          "ew-raid-p12s.classicalConcepts2ActualNoFlip": Driver.text(noFlip),
        },
        (),
      )
      run.log(100.0, Input.cast("8682", pallas, None, None))->ignore
      run.log(150.0, mark("01D4", ~target=buddy, ()))->ignore
      if noFlip {
        run.log(180.0, Input.cast("8331", pallas, None, None))->ignore
      }
      run.log(200.0, Input.cast("8331", pallas, None, None))->ignore
      run.log(6500.0, mark("0172", ()))->ignore
      run.log(6510.0, Input.gain("DE8", pallas, player, None, None))->ignore
      let board = [
        ["16184", "16183", "16184", "16185"],
        ["16183", "16185", "16183", "16184"],
        ["16185", "16184", "16185", "16183"],
      ]
      board->Array.forEachWithIndex(
        (colors, ordinal) => {
          let rowIndex = Int.toFloat(ordinal)
          colors->Array.forEachWithIndex(
            (color, ordinal) => {
              let column = Int.toFloat(ordinal)
              let index = rowIndex *. 4.0 +. column
              let id = hex(1073745920.0 +. index)
              run.log(
                6600.0 +. index,
                add(id, color, "12388", 88.0 +. column *. 8.0, 84.0 +. rowIndex *. 8.0),
              )->ignore
            },
          )
        },
      )
      equal(run.tick(8699.0).alerts, [])
      partial(
        run.tick(8700.0).alerts,
        [
          {
            "messageKey": key,
            "durationMs": durationMs,
            "values": {"column": "outsideWest", "row": row, "lean": lean},
          },
        ],
      )
      equal(run.failures, [])
    },
  )
)

check(
  "p12s",
  "reports only distinct Caloric transfers and retains Pangenesis' opening color assignment",
  () => {
    let run = setup()
    run.log(100.0, Input.cast("8338", pallas, None, None))->ignore
    run.log(2000.0, Input.cast("833F", pallas, None, None))->ignore
    run.log(2100.0, Input.gain("E09", pallas, player, Some("01"), Some(20.0)))->ignore
    run.log(2110.0, Input.gain("E22", pallas, player, Some("00"), Some(20.0)))->ignore
    run.log(2120.0, Input.gain("DF8", pallas, player, Some("00"), Some(20.0)))->ignore
    partial(run.tick(2610.0).alerts, [{"messageKey": "longLight"}])
    run.log(5000.0, Input.cast("8338", pallas, None, None))->ignore
    partial(
      run.log(5200.0, Input.gain("E08", pallas, player, None, None)).alerts,
      [{"messageKey": "passFire"}],
    )
    equal(run.log(5210.0, Input.gain("E08", pallas, player, None, None)).alerts, [])
    partial(
      run.log(6200.0, Input.gain("E08", pallas, buddy, None, None)).alerts,
      [{"messageKey": "moveAway"}],
    )
    equal(run.failures, [])
  },
)

check("p12s", "selects the first pair of Engravement tower positions after the clone query", () => {
  let run = setup(~options=dict{"ew-raid-p12s.engravement1DropTower": "quadrant"}, ())
  let adds = [
    {...anthropos, id: "40000010"},
    {...anthropos, id: "40000011"},
    {...anthropos, id: "40000012"},
    {...anthropos, id: "40000013"},
  ]
  adds->Array.forEachWithIndex((actor, ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(100.0 +. index, tether(index < 2.0 ? "00EA" : "00E9", actor, buddy))->ignore
  })
  let actionSequence = "000000A1"
  run.log(
    200.0,
    Input.action("8305", athena, Some({actionSequence, targetIndex: 1.0, targetCount: 2.0})),
  )->ignore
  run.log(201.0, Input.action("8305", athena, Some({actionSequence: actionSequence})))->ignore
  let frame = run.log(500.0, Input.gain("DFB", athena, player, None, None))
  let request = run.request(Some(frame))
  partial(request, {"actorIds": adds->Array.map(actor => actor.id)})
  let positions: array<PositionQueryFields.sample> = [
    {actorId: "40000010", x: 97.0, y: 75.0, sampledAtMs: 500.0},
    {actorId: "40000011", x: 125.0, y: 97.0, sampledAtMs: 500.0},
    {actorId: "40000012", x: 103.0, y: 125.0, sampledAtMs: 500.0},
    {actorId: "40000013", x: 75.0, y: 103.0, sampledAtMs: 500.0},
  ]
  partial(
    run.reply(501.0, request, PositionQuery.Positions({positions: positions})).alerts,
    [
      {
        "messageKey": "dropTowerTwoSpots",
        "values": {"color": "light", "first": "SW", "second": "NW"},
      },
    ],
  )
  equal(run.failures, [])
})

check(
  "p12s",
  "announces each Palladion White Flame group once across interleaved observations",
  () => {
    let run = setup()
    run.log(283000.0, Input.cast("82F5", athena, None, None))->ignore
    run.tick(285000.0)->ignore
    partial(
      run.log(291000.0, Input.action("82EF", anthropos, Some({actionSequence: "1A"}))).alerts,
      [{"messageKey": "whiteFlameGroup", "values": {"first": 6.0, "second": 8.0}}],
    )
    partial(
      run.log(297000.0, Input.action("82EF", anthropos, Some({actionSequence: "1B"}))).alerts,
      [{"messageKey": "whiteFlameGroup", "values": {"first": 1.0, "second": 3.0}}],
    )
    equal(
      run.log(297001.0, Input.action("82EF", anthropos, Some({actionSequence: "001a"}))).alerts,
      [],
    )
    partial(
      run.log(303000.0, Input.action("82EF", anthropos, None)).alerts,
      [{"messageKey": "whiteFlameGroup", "values": {"first": 2.0, "second": 4.0}}],
    )
  },
)

[
  ("110", "engravementDropSide", Replay.raw({"color": "light", "spot": "corner"})),
  ("", "dropTowerColor", Replay.raw({"color": "light"})),
]->Array.forEach(((targetX, key, values)) =>
  check(
    "p12s",
    `uses the player's Shock coordinate for Engravement (${Driver.text(targetX)})`,
    () => {
      let run = setup()
      run.log(100.0, Input.action("8305", athena, Some({actionSequence: "1A"})))->ignore
      run.log(200.0, Input.action("8305", athena, None))->ignore
      run.log(201.0, Input.action("8305", athena, Some({actionSequence: "001a"})))->ignore
      run.log(300.0, Input.action("8305", athena, None))->ignore
      run.log(400.0, Input.gain("DFB", athena, player, None, None))->ignore
      run.log(450.0, castAt("82F1", anthropos, 75.0, 97.0))->ignore
      let fields = Input.action("8312", athena, Some({target: player}))->String.split("|")
      fields->Array.setUnsafe(LogLineDefinitions.fieldIndex("21", "x"), "100")
      fields->Array.setUnsafe(LogLineDefinitions.fieldIndex("21", "targetX"), targetX)
      partial(
        run.log(500.0, fields->Array.join("|")).alerts,
        [{"messageKey": key, "values": values}],
      )
      equal(run.failures, [])
    },
  )
)

let engrave = actionSequence => Input.action("8305", athena, Some({actionSequence: actionSequence}))
check("p12s", "skips both spread warnings after early removal in the second Engravement", () => {
  let run = setup()
  run.log(100.0, engrave("01"))->ignore
  run.log(200.0, engrave("02"))->ignore
  run.log(300.0, Input.gain("DFA", athena, player, Some("00"), Some(15.0)))->ignore
  run.log(
    400.0,
    "StatusRemove 1E:DFA:Effect:0.00:40000001:Athena:10000001:Player:00:50000:50000",
  )->ignore
  equal(run.tick(6800.0).alerts, [])
  equal(run.tick(11300.0).alerts, [])
})

check("p12s", "refreshes the third mark deadline and keeps the bait after natural expiry", () => {
  let run = setup()
  run.log(100.0, engrave("01"))->ignore
  run.log(200.0, engrave("02"))->ignore
  run.log(300.0, engrave("03"))->ignore
  let mark = Input.gain("DFF", athena, player, Some("00"), Some(12.0))
  partial(run.log(400.0, mark).alerts, [{"messageKey": "crossOnYou"}])
  run.log(1400.0, mark)->ignore
  equal(run.tick(8400.0).alerts, [])
  partial(run.tick(9400.0).alerts, [{"messageKey": "dropCross"}])
  equal(run.tick(12400.0).alerts, [])
  partial(run.tick(13400.0).alerts, [{"messageKey": "baitLineCleaves"}])
})

check("p12s", "cancels both pending spread warnings on the third Engravement", () => {
  let run = setup()
  run.log(100.0, engrave("01"))->ignore
  run.log(200.0, engrave("02"))->ignore
  run.log(300.0, Input.gain("DFA", athena, player, Some("00"), Some(15.0)))->ignore
  run.log(400.0, engrave("03"))->ignore
  equal(run.tick(11300.0).alerts, [])
})

check("p12s", "keeps both original spread deadlines while the second mark is active", () => {
  let run = setup()
  run.log(100.0, engrave("01"))->ignore
  run.log(200.0, engrave("02"))->ignore
  run.log(300.0, Input.gain("DFA", athena, player, Some("00"), Some(15.0)))->ignore
  partial(run.tick(6800.0).alerts, [{"messageKey": "spreadLater"}])
  partial(run.tick(11300.0).alerts, [{"messageKey": "global.spread"}])
})

check("p12s", "collects one tower partner at the first third-round deadline", () => {
  let run = setup()
  run.log(100.0, engrave("01"))->ignore
  run.log(200.0, engrave("02"))->ignore
  run.log(300.0, engrave("03"))->ignore
  let tower = Input.gain("DFB", athena, player, Some("00"), Some(12.0))
  run.log(400.0, tower)->ignore
  run.log(500.0, tower)->ignore
  run.log(600.0, Input.gain("DFC", athena, buddy, Some("00"), Some(12.0)))->ignore
  partial(
    run.tick(700.0).alerts,
    [{"messageKey": "engravementTowerOnYou", "values": {"partner": buddy.name}}],
  )
  equal(run.tick(800.0).alerts, [])
})

["DF8", "DF9"]->Array.forEach(lost =>
  check("p12s", "resolves the next tower after losing " ++ lost ++ " during a dark tilt", () => {
    let run = setup()
    run.log(100.0, Input.cast("8338", pallas, None, None))->ignore
    run.log(2000.0, Input.cast("833F", pallas, None, None))->ignore
    run.log(2100.0, Input.gain("E22", pallas, player, Some("00"), Some(20.0)))->ignore
    run.log(2110.0, Input.gain("DF8", pallas, player, Some("00"), Some(20.0)))->ignore
    run.tick(2600.0)->ignore
    run.log(3000.0, Input.action("8344", pallas, Some({target: player})))->ignore
    run.log(3100.0, Input.gain("DF9", pallas, player, Some("00"), Some(15.0)))->ignore
    run.log(3200.0, Input.gain("DF8", pallas, buddy, Some("00"), Some(15.0)))->ignore
    run.log(
      3300.0,
      `StatusRemove 1E:${lost}:Effect:0.00:40000002:Pallas Athena:10000001:Player:00:50000:50000`,
    )->ignore
    if lost == "DF8" {
      partial(run.tick(3700.0).alerts, [{"messageKey": "lightTowerSwitch"}])
    } else {
      equal(run.tick(3700.0).alerts, [])
    }
  })
)

check("p12s", "replaces an unobserved wing anchor with the final phase Grasp anchor", () => {
  let run = setup()
  run.log(50.0, mark("0123", ()))->ignore
  run.log(100.0, Input.cast("82E8", athena, None, None))->ignore
  run.log(10000.0, Input.cast("8682", pallas, None, None))->ignore
  run.log(10100.0, mark("02D4", ()))->ignore
  partial(
    run.log(11000.0, Input.cast("831A", pallas, None, None)).alerts,
    [{"messageKey": "tankBusterCleavesOnYou"}],
  )
})

check("p12s", "keeps a learned wing offset when a different marker precedes Grasp", () => {
  let run = setup()
  run.log(100.0, Input.cast("82E8", athena, None, None))->ignore
  run.log(200.0, mark("02A9", ~target=athena, ()))->ignore
  run.log(10000.0, Input.cast("8682", pallas, None, None))->ignore
  run.log(10050.0, mark("0272", ~target=buddy, ()))->ignore
  run.log(10100.0, mark("02D4", ()))->ignore
  partial(
    run.log(11000.0, Input.cast("831A", pallas, None, None)).alerts,
    [{"messageKey": "tankBusterCleavesOnYou"}],
  )
})

[(buddy, otherTank), (otherTank, buddy)]->Array.forEach(((first, second)) =>
  [first, second]->Array.forEach(repeat =>
    check(
      "p12s",
      `Glaukopis keeps the conflict after ${first.name}, ${second.name}, ${repeat.name}`,
      () => {
        let run = startGlaukopis()
        [first, second, repeat]->Array.forEachWithIndex(
          (target, i) =>
            run.log(100000.0 +. Int.toFloat(i), secondCleave("A1", target, 0.0, 1.0))->ignore,
        )
        equal(run.tick(100100.0).alerts, [])
        run.log(120000.0, Input.cast("82FC", athena, Some(player), None))->ignore
        run.log(126000.0, secondCleave("A2", buddy, 0.0, 1.0))->ignore
        partial(run.tick(126100.0).alerts, [{"messageKey": "global.tankSwap"}])
        equal(run.failures, [])
      },
    )
  )
)

[true, false]->Array.forEach(missingFirst =>
  check("p12s", `incomplete Glaukopis index missing first=${Driver.text(missingFirst)}`, () => {
    let run = startGlaukopis()
    let unknown = secondCleave("A1", {id: "E0000000", name: ""}, 0.0, 2.0)
    let known = secondCleave("A1", buddy, 1.0, 2.0)
    let rows = missingFirst ? [unknown, known] : [known, unknown]
    rows->Array.forEachWithIndex((row, i) => run.log(100000.0 +. Int.toFloat(i), row)->ignore)
    equal(run.tick(100100.0).alerts, [])
    equal(run.failures, [])
  })
)
