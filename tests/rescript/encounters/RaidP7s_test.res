open EncounterTimelineScenario
let registration = registration("ew-raid-p7s")
let boss: Input.actor = {id: "40000001", name: "Agdistis"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let enter = () => {
  let run = createDriver(registration, "p7s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43E", "elapsedMs": 0.0}))->ignore
  run.log(
    1.0,
    `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
  )->ignore
  run
}
let marker = id => {
  `TargetIcon 1B:${Driver.text(other.id)}:${Driver.text(other.name)}:0000:0000:${id}:0000:0000:0000`
}
let minotaurTether = (targetId, ~tetherId="0039", ()) => {
  `Tether 23:40000020:Immature Minotaur:${targetId}:Target:0000:0000:${Driver.text(tetherId)}:0:0:0`
}
check("p7s", "uses the two ID-ordered birds at the Forbidden Fruit deadline", () => {
  let run = enter()
  for roundIndex in 0 to 13 - 1 {
    let index = Int.toFloat(roundIndex)
    let id = hex(1073741840.0 +. index)->String.toUpperCase
    run.log(
      63000.0 +. index,
      `AddCombatant 03:${Driver.text(
          id,
        )}:Forbidden Fruit:00:90:0000:0::0:1:100:100:0:0:0:0:0:0:0:0`,
    )->ignore
  }
  let row: Input.aim = {actionSequence: "70000001"}
  run.log(64500.0, Input.action("7811", boss, Some(row)))->ignore
  run.log(
    64501.0,
    Input.action("7811", boss, Some({...row, targetIndex: 1.0, targetCount: 2.0})),
  )->ignore
  equal(run.tick(64999.0).positionRequests, [])
  let request = run.request(Some(run.tick(65000.0)))
  partial(request, {"actorIds": ["40000018", "40000019"]})
  let frame = run.reply(
    65020.0,
    request,
    PositionQuery.Positions({
      positions: [
        {actorId: "40000018", x: 88.0, y: 82.0, sampledAtMs: 65010.0},
        {actorId: "40000019", x: 110.0, y: 91.0, sampledAtMs: 65010.0},
      ],
    }),
  )
  partial(frame.alerts, [{"messageKey": "platform", "values": {"side": "left"}}])
})

check("p7s", "preserves the Purgation order and marks an absent effect as unknown", () => {
  let run = enter()
  run.log(79000.0, marker("013E"))->ignore
  run.log(397000.0, Input.gain("CEE", boss, player, Some("00"), Some(10.0)))->ignore
  run.log(397010.0, Input.gain("D42", boss, player, Some("00"), Some(25.0)))->ignore
  run.log(397020.0, Input.gain("D44", boss, player, Some("00"), Some(55.0)))->ignore
  equal(run.tick(397499.0).alerts, [])
  partial(
    run.tick(397500.0).alerts,
    [
      {
        "messageKey": "purgationOrder",
        "durationMs": 55000.0,
        "values": {"first": "spread", "second": "stack", "third": "unknown", "fourth": "stack"},
      },
    ],
  )
  partial(run.log(401500.0, marker("00A6")).alerts, [{"messageKey": "purgation.spread"}])
  partial(run.log(416500.0, marker("00A6")).alerts, [{"messageKey": "purgation.stack"}])
  equal(run.log(431500.0, marker("00A6")).alerts, [])
  partial(run.log(446500.0, marker("00A6")).alerts, [{"messageKey": "purgation.stack"}])
})

let enterPurgation = () => {
  let run = enter()
  run.log(79000.0, marker("013E"))->ignore
  run.log(397000.0, Input.gain("CEE", boss, player, Some("00"), Some(10.0)))->ignore
  run.log(397001.0, Input.gain("D42", boss, player, Some("00"), Some(25.0)))->ignore
  run.log(397002.0, Input.gain("D40", boss, player, Some("00"), Some(40.0)))->ignore
  run.log(397003.0, Input.gain("D44", boss, player, Some("00"), Some(55.0)))->ignore
  run
}

[(true, true), (false, true), (false, false)]->Array.forEach(((firstMarker, firstRow)) =>
  check(
    "p7s",
    `keeps the second Purgation marker in slot two, firstMarker=${Driver.text(
        firstMarker,
      )} firstRow=${Driver.text(firstRow)}`,
    () => {
      let run = enterPurgation()
      run.tick(397500.0)->ignore
      if firstMarker {
        run.log(401500.0, marker("00A6"))->ignore
      }
      let actionSequence = "70000001"
      if firstRow {
        run.log(
          407500.0,
          Input.action("781C", boss, Some({actionSequence: actionSequence})),
        )->ignore
      }
      run.log(407500.0, Input.action("781B", boss, None))->ignore
      run.log(
        407501.0,
        Input.action("781C", boss, Some({actionSequence, targetIndex: 1.0, targetCount: 3.0})),
      )->ignore
      run.log(
        407502.0,
        Input.action("781C", boss, Some({actionSequence, targetIndex: 2.0, targetCount: 3.0})),
      )->ignore
      partial(run.log(416500.0, marker("00A6")).alerts, [{"messageKey": "purgation.stack"}])
      run.log(422500.0, Input.action("781C", boss, None))->ignore
      partial(run.log(431500.0, marker("00A6")).alerts, [{"messageKey": "purgation.spread"}])
    },
  )
)

check("p7s", "uses Aero III for a Purgation round without its reminder or Holy III", () => {
  let run = enterPurgation()
  run.log(407500.0, Input.action("781B", boss, Some({targetIndex: 1.0, targetCount: 4.0})))->ignore
  partial(run.log(416500.0, marker("00A6")).alerts, [{"messageKey": "purgation.stack"}])
  run.log(422500.0, Input.action("781C", boss, None))->ignore
  run.log(422501.0, Input.action("781B", boss, None))->ignore
  partial(run.log(431500.0, marker("00A6")).alerts, [{"messageKey": "purgation.spread"}])
})

check("p7s", "groups Purgation hits until exactly one second after the first impact", () => {
  let run = enterPurgation()
  run.log(407500.0, Input.action("781C", boss, None))->ignore
  run.log(408499.0, Input.action("781B", boss, None))->ignore
  run.log(408500.0, Input.action("781C", boss, Some({actionSequence: "70000002"})))->ignore
  partial(run.log(416500.0, marker("00A6")).alerts, [{"messageKey": "purgation.spread"}])
})

[(3.0, 100.0), (150.0, 200.0)]->Array.forEach(((finalOffset, warningOffset)) =>
  check("p7s", `warns a complete Famine group at +${Driver.text(warningOffset)} ms`, () => {
    let run = enter()
    run.log(500000.0, Input.cast("7A4F", boss, None, None))->ignore
    ["10000003", "10000004", "10000005"]->Array.forEachWithIndex(
      (target, ordinal) => {
        let index = Int.toFloat(ordinal)
        run.log(501000.0 +. index, minotaurTether(target, ()))->ignore
      },
    )
    equal(run.log(501000.0 +. finalOffset, minotaurTether("10000006", ())).alerts, [])
    equal(run.tick(501000.0 +. warningOffset -. 1.0).alerts, [])
    partial(
      run.tick(501000.0 +. warningOffset).alerts,
      [{"messageKey": "famineNoTether", "severity": "alert", "dueMs": 501000.0 +. warningOffset}],
    )
    equal(run.tick(501300.0).alerts, [])
  })
)

check("p7s", "leaves an incomplete Famine group silent and starts the next group fresh", () => {
  let run = enter()
  run.log(500000.0, Input.cast("7A4F", boss, None, None))->ignore
  run.log(501000.0, minotaurTether(other.id, ()))->ignore
  run.log(501010.0, minotaurTether(other.id, ~tetherId="0001", ()))->ignore
  equal(run.tick(501200.0).alerts, [])
  run.log(511000.0, Input.cast("7A4F", boss, None, None))->ignore
  ["10000003", "10000004", "10000005"]->Array.forEachWithIndex((target, ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(512000.0 +. index, minotaurTether(target, ()))->ignore
  })
  equal(run.tick(512200.0).alerts, [])
})

check(
  "p7s",
  "uses the first matching tether's +100 ms deadline for an untethered fourth Fruit",
  () => {
    let run = enter()
    [64500.0, 119200.0, 162700.0, 205300.0]->Array.forEach(at => {
      run.log(at, Input.action("7811", boss, None))->ignore
    })
    let tethers = ["0001", "0006", "0006", "0006", "0006", "0039"]
    tethers->Array.forEachWithIndex((tether, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(
        210000.0 +. index,
        minotaurTether(`1000000${Driver.text(index +. 2.0)}`, ~tetherId=tether, ()),
      )->ignore
    })
    run.log(210010.0, minotaurTether("10000002", ()))->ignore
    equal(run.tick(210099.0).alerts, [])
    partial(
      run.tick(210100.0).alerts,
      [{"messageKey": "noTether", "severity": "info", "dueMs": 210100.0}],
    )
    equal(run.tick(210300.0).alerts, [])
  },
)

check("p7s", "keeps the Fruit 4 fallback on the first collection-closing tether's deadline", () => {
  let run = enter()
  [64500.0, 119200.0, 162700.0, 205300.0]->Array.forEach(at => {
    run.log(at, Input.action("7811", boss, None))->ignore
  })
  let tethers = [
    (0.0, "0001"),
    (90.0, "0006"),
    (130.0, "0006"),
    (140.0, "0006"),
    (150.0, "0006"),
    (160.0, "0039"),
  ]
  tethers->Array.forEachWithIndex(((offset, tether), ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(
      210000.0 +. offset,
      minotaurTether(`1000000${Driver.text(index +. 2.0)}`, ~tetherId=tether, ()),
    )->ignore
  })
  equal(run.tick(210230.0).alerts, [])
  equal(run.tick(210289.0).alerts, [])
  partial(run.tick(210290.0).alerts, [{"messageKey": "noTether", "dueMs": 210290.0}])
  equal(run.tick(210500.0).alerts, [])
})

[50.0, 120.0]->Array.forEach(offset =>
  check(
    "p7s",
    `warns 100 ms after a Famine tether on you arriving ${Driver.text(offset)} ms into collection`,
    () => {
      let run = enter()
      run.log(500000.0, Input.cast("7A4F", boss, None, None))->ignore
      run.log(501000.0, minotaurTether(other.id, ()))->ignore
      run.log(501000.0 +. offset, minotaurTether(player.id, ()))->ignore
      run.log(501001.0 +. offset, minotaurTether(player.id, ~tetherId="0001", ()))->ignore
      equal(run.tick(501099.0 +. offset).alerts, [])
      partial(
        run.tick(501100.0 +. offset).alerts,
        [{"messageKey": "famineMinotaurTether", "severity": "info"}],
      )
      run.log(501180.0 +. offset, minotaurTether(player.id, ()))->ignore
      equal(run.tick(501400.0).alerts, [])
    },
  )
)

check("p7s", "another player's Purgation starts the order before my first assignment", () => {
  let run = enter()
  run.log(100.0, marker("013E"))->ignore
  run.log(1000.0, Input.gain("CEC", boss, player, Some("00"), Some(8.0)))->ignore
  run.log(2000.0, Input.gain("CEE", boss, other, Some("00"), Some(8.0)))->ignore
  equal(run.log(4000.0, marker("00A6")).alerts, [])
  run.log(5000.0, Input.gain("CEF", boss, player, Some("00"), Some(20.0)))->ignore
  partial(run.log(19000.0, marker("00A6")).alerts, [{"messageKey": "purgation.stack"}])
})
