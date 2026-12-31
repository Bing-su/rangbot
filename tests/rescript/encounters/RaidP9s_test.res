open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Kokytos"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let northOrb: Input.actor = {id: "40000002", name: "Ball of Levin"}
let eastOrb: Input.actor = {id: "40000003", name: "Ball of Levin"}
let run = () => {
  let driver = createDriver(registration("ew-raid-p9s"), "p9s", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47C", "elapsedMs": 0.0}))->ignore
  driver.log(
    1.0,
    `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
  )->ignore
  driver
}
let marker = (id, ~target=player, ()) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
let orb = (actor: Input.actor, x, y) => {
  `AddCombatant 03:${Driver.text(actor.id)}:${Driver.text(
      actor.name,
    )}:00:5A:0000:00::0:0:100:100:0:0:0:0:${Driver.text(x)}:${Driver.text(y)}:0:0`
}
[
  ("8167", "outThenBack", "inAndBack"),
  ("8168", "inThenBack", "inAndBack"),
  ("8169", "outThenFront", "inAndFront"),
  ("816A", "inThenFront", "inAndFront"),
]->Array.forEach(((ability, cast, followup)) =>
  check("p9s", `uses Combination ${ability} to call the cast and following Roundhouse`, () => {
    let fight = run()
    partial(
      fight.log(180000.0, Input.cast(ability, boss, None, None)).alerts,
      [{"messageKey": cast, "dueMs": 180000.0}],
    )
    partial(
      fight.log(186000.0, Input.action("8238", boss, None)).alerts,
      [{"messageKey": followup, "dueMs": 186000.0}],
    )
  })
)

[true, false]->Array.forEach(both =>
  check(
    "p9s",
    `uses the first two observed Levin orbs when both are available (${Driver.text(both)})`,
    () => {
      let fight = run()
      fight.log(100.0, marker("01D4", ~target=other, ()))->ignore
      fight.log(180000.0, orb(northOrb, 100.0, 80.0))->ignore
      fight.log(180001.0, orb(eastOrb, 120.0, 100.0))->ignore
      fight.log(181000.0, Input.cast("817D", boss, None, None))->ignore
      fight.log(181010.0, marker("004F", ~target=northOrb, ()))->ignore
      if both {
        fight.log(181020.0, marker("0051", ~target=eastOrb, ()))->ignore
      }
      equal(fight.tick(182499.0).alerts, [])
      let expected = both
        ? [{"messageKey": "orbRotation", "values": {"dir": "N", "rotation": "cw"}}]
        : []
      partial(fight.tick(182500.0).alerts, expected)
    },
  )
)

check(
  "p9s",
  "advances past the first dash exactly once when its first effect row is missing",
  () => {
    let fight = run()
    fight.log(100.0, marker("01D4", ~target=other, ()))->ignore
    fight.log(181000.0, marker("0056", ()))->ignore
    fight.log(185000.0, Input.action("817D", boss, None))->ignore
    let packet: Input.aim = {actionSequence: "B000042A", targetCount: 4.0}
    equal(
      fight.log(190000.0, Input.action("8180", boss, Some({...packet, targetIndex: 2.0}))).alerts,
      [],
    )
    equal(
      fight.log(190100.0, Input.action("8180", boss, Some({...packet, targetIndex: 3.0}))).alerts,
      [],
    )
    equal(fight.tick(190999.0).alerts, [])
    partial(fight.tick(191000.0).alerts, [{"messageKey": "soakTower"}])
    equal(fight.log(195000.0, Input.action("8180", boss, None)).alerts, [])
    partial(
      fight.log(200000.0, Input.action("8180", boss, None)).alerts,
      [{"messageKey": "baitDash"}],
    )
  },
)

check(
  "p9s",
  "keeps Firemeld assignments on their original wave when target rows interleave",
  () => {
    let fight = run()
    fight.log(100.0, marker("01D4", ~target=other, ()))->ignore
    fight.log(230000.0, marker("0056", ()))->ignore
    fight.log(233500.0, Input.action("817D", boss, None))->ignore
    fight.log(238400.0, Input.action("8180", boss, Some({actionSequence: "1A"})))->ignore
    partial(fight.tick(239400.0).alerts, [{"messageKey": "soakTower", "dueMs": 239400.0}])
    fight.log(244100.0, Input.action("8180", boss, Some({actionSequence: "1B"})))->ignore
    equal(
      fight.log(
        244101.0,
        Input.action(
          "8180",
          boss,
          Some({actionSequence: "001a", targetIndex: 1.0, targetCount: 8.0}),
        ),
      ).alerts,
      [],
    )
    partial(
      fight.log(249700.0, Input.action("8180", boss, None)).alerts,
      [{"messageKey": "baitDash", "dueMs": 249700.0}],
    )
  },
)

check(
  "p9s",
  "keeps tower recovery on its original wave when a previous Shock target arrives late",
  () => {
    let fight = run()
    fight.log(100.0, marker("01D4", ~target=other, ()))->ignore
    fight.log(230000.0, marker("0056", ()))->ignore
    fight.log(233500.0, Input.action("817D", boss, None))->ignore
    fight.log(
      239400.0,
      Input.action("8182", boss, Some({actionSequence: "1A", targetIndex: 1.0, targetCount: 8.0})),
    )->ignore
    fight.log(245200.0, Input.action("8181", boss, None))->ignore
    equal(
      fight.log(
        246300.0,
        Input.action(
          "8182",
          boss,
          Some({actionSequence: "001a", targetIndex: 2.0, targetCount: 8.0}),
        ),
      ).alerts,
      [],
    )
    partial(
      fight.log(250700.0, Input.action("8181", boss, None)).alerts,
      [{"messageKey": "baitDash", "dueMs": 250700.0}],
    )
  },
)

["8181", "8182"]->Array.forEach(shockAbility =>
  check(
    "p9s",
    `uses tower resolution ${shockAbility} to recover a missing Firemeld without shifting the next assignment`,
    () => {
      [true, false]->Array.forEach(
        seesFiremeld => {
          let fight = run()
          fight.log(100.0, marker("01D4", ~target=other, ()))->ignore
          fight.log(230000.0, marker("0056", ()))->ignore
          fight.log(233500.0, Input.action("817D", boss, None))->ignore
          let firemeld = seesFiremeld
            ? fight.log(238400.0, Input.action("8180", boss, None)).alerts
            : []
          equal(firemeld, [])
          equal(fight.tick(239399.0).alerts, [])
          let shock: Input.aim = {actionSequence: "B000052A"}
          let first =
            shockAbility == "8181" ? shock : {...shock, targetCount: 8.0, targetIndex: 1.0}
          let towerFrame = fight.log(239400.0, Input.action(shockAbility, boss, Some(first)))
          let nextFrame =
            shockAbility == "8181"
              ? fight.tick(239401.0)
              : fight.log(
                  239401.0,
                  Input.action(
                    shockAbility,
                    boss,
                    Some({...shock, targetCount: 8.0, targetIndex: 2.0}),
                  ),
                )
          partial(
            towerFrame.alerts->Array.concat(nextFrame.alerts),
            [{"messageKey": "soakTower", "dueMs": 239400.0}],
          )
          equal(fight.log(244100.0, Input.action("8180", boss, None)).alerts, [])
          equal(fight.log(245200.0, Input.action("8181", boss, None)).alerts, [])
          partial(
            fight.log(249700.0, Input.action("8180", boss, None)).alerts,
            [{"messageKey": "baitDash", "dueMs": 249700.0}],
          )
        },
      )
    },
  )
)

check(
  "p9s",
  "consumes Dualspell pairing and Roundhouse facing after their respective follow-ups",
  () => {
    let fight = run()
    fight.log(30000.0, Input.cast("8154", boss, None, None))->ignore
    partial(
      fight.log(38000.0, Input.action("8122", boss, None)).alerts,
      [{"messageKey": "outPartners"}],
    )
    partial(
      fight.log(68000.0, Input.action("8123", boss, None)).alerts,
      [{"messageKey": "global.getIn"}],
    )
    fight.log(180000.0, Input.cast("8167", boss, None, None))->ignore
    partial(
      fight.log(186000.0, Input.action("8238", boss, None)).alerts,
      [{"messageKey": "inAndBack"}],
    )
    partial(
      fight.log(210000.0, Input.action("8239", boss, None)).alerts,
      [{"messageKey": "global.getOut"}],
    )
  },
)

check(
  "p9s",
  "keeps the new Dualspell pairing when an older symbol target row arrives after another symbol",
  () => {
    let fight = run()
    fight.log(55500.0, Input.cast("8154", boss, None, None))->ignore
    fight.log(63700.0, Input.action("8122", boss, Some({actionSequence: "1A"})))->ignore
    fight.log(68600.0, Input.cast("8155", boss, None, None))->ignore
    fight.log(76700.0, Input.action("8123", boss, Some({actionSequence: "1B"})))->ignore
    fight.log(81600.0, Input.cast("8154", boss, None, None))->ignore
    equal(
      fight.log(
        81601.0,
        Input.action(
          "8122",
          boss,
          Some({actionSequence: "001a", targetIndex: 1.0, targetCount: 8.0}),
        ),
      ).alerts,
      [],
    )
    partial(
      fight.log(89700.0, Input.action("8123", boss, None)).alerts,
      [{"messageKey": "inPartners", "dueMs": 89700.0}],
    )
  },
)

check("p9s", "consumes only the latest Dualspell even when the symbol contradicts it", () => {
  let fight = run()
  fight.log(100.0, Input.cast("8154", boss, None, None))->ignore
  fight.log(200.0, Input.cast("8185", boss, None, None))->ignore
  partial(
    fight.log(300.0, Input.action("8122", boss, None)).alerts,
    [{"messageKey": "global.getOut"}],
  )
  partial(
    fight.log(400.0, Input.action("8123", boss, None)).alerts,
    [{"messageKey": "global.getIn"}],
  )
})

check("p9s", "a suppressed Roundhouse leaves the new Combination for the next impact", () => {
  let fight = run()
  fight.log(100.0, Input.action("8238", boss, None))->ignore
  fight.log(200.0, Input.cast("8169", boss, None, None))->ignore
  equal(fight.log(300.0, Input.action("8239", boss, None)).alerts, [])
  partial(
    fight.log(15100.0, Input.action("8239", boss, None)).alerts,
    [{"messageKey": "outAndFront"}],
  )
})
