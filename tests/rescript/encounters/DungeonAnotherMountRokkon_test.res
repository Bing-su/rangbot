open EndwalkerDungeonScenario
let normal = registration("ew-dungeon-another-mount-rokkon")
let savage = registration("ew-dungeon-another-mount-rokkon-savage")
type member = {actor: Input.actor, job: int}
let shishio: Input.actor = {id: "40000001", name: "Shishio"}
let gorai: Input.actor = {id: "40000002", name: "Gorai the Uncaged"}
let moko: Input.actor = {id: "40000003", name: "Moko the Restless"}
let tankMember: member = {actor: {id: "10000001", name: "Tank"}, job: JobIds.jobIds.pld}
let tank = tankMember.actor
let healerMember: member = {actor: {id: "10000002", name: "Healer"}, job: JobIds.jobIds.whm}
let healer = healerMember.actor
let meleeMember: member = {actor: {id: "10000003", name: "Melee"}, job: JobIds.jobIds.mnk}
let melee = meleeMember.actor
let rangedMember: member = {actor: {id: "10000004", name: "Ranged"}, job: JobIds.jobIds.brd}
let ranged = rangedMember.actor
let createRun = (~hard=false, ~options=Dict.make(), ()) => {
  let run = createDriver(hard ? savage : normal, "another-rokkon-test", Some("en"), Some(options))
  run.next(Driver.wire(Input.zone(1.0, 0.0, hard ? "484" : "483")))->ignore
  run.log(0.0, `ChangePrimaryPlayer 02:${Driver.text(tank.id)}:${Driver.text(tank.name)}`)->ignore
  run.log(1.0, "260 104:0:0:1:0")->ignore
  run
}
let roster = (run: Driver.driver) => {
  run.next(
    Driver.wire({
      "kind": "overlayEvent",
      "elapsedMs": 2,
      "payload": Driver.json({
        "type": "PartyChanged",
        "party": [tankMember, healerMember, meleeMember, rangedMember]->Array.map(({
          actor,
          job,
        }) => {
          {
            "id": actor.id,
            "name": actor.name,
            "job": job,
            "worldId": 0,
            "level": 90,
            "flags": 1,
            "inParty": true,
            "contentId": 0,
            "objectId": Float.parseInt(actor.id, ~radix=16),
            "territoryType": 1155,
            "partyType": "Party",
          }
        }),
        "partyInfo": {
          "allianceFlags": 0,
          "currentPartyFlags": 0,
          "memberCount": 4,
          "partyId": 0,
          "partyId_2": 0,
          "partyLeaderIndex": 0,
        },
      }),
    }),
  )->ignore
}
let wailEffects = (run: Driver.driver, at, other, stackDuration) => {
  run.log(at, Input.gain("DEC", shishio, tank, Some("00"), Some(stackDuration)))->ignore
  run.log(at +. 10.0, Input.gain("DEC", shishio, other, Some("00"), Some(stackDuration)))->ignore
  run.log(at +. 20.0, Input.gain("DEB", shishio, ranged, Some("00"), Some(13.0)))->ignore
}
[(false, "8417", "8415", "8418", "8419"), (true, "843E", "843C", "843F", "8440")]->Array.forEach(((
  hard,
  wail,
  vortex,
  spread,
  stack,
)) =>
  check(
    "another-mount-rokkon",
    `pairs Wailing and advances Vortex from its first impact in difficulty ${Bool.toString(hard)}`,
    () => {
      let replay = omit => {
        let run = createRun(~hard, ())
        roster(run)->ignore
        if omit != "earlier wail" {
          run.log(1000.0, Input.cast(wail, shishio, None, Some({castTimeSeconds: 3.0})))->ignore
        }
        run.log(4000.0, Input.action(wail, shishio, None))->ignore
        wailEffects(run, 4050.0, healer, 6.0)->ignore
        equal(run.tick(4549.0).alerts, [])
        partial(
          run.tick(4550.0).alerts,
          [
            someObject({
              "messageKey": "groupSequence",
              "values": {"first": "melee", "second": "spread"},
            }),
            someObject({
              "messageKey": "stackPlayers",
              "values": {"player1": "Healer", "player2": "Tank"},
            }),
          ],
        )
        run.log(10000.0, Input.cast(wail, shishio, None, None))->ignore
        wailEffects(run, 10500.0, melee, 22.0)->ignore
        equal(run.tick(11000.0).alerts, [])
        partial(
          at(run.log(12000.0, Input.cast(vortex, shishio, None, None)).alerts, 0),
          {
            "messageKey": "vortexSequence",
            "values": {
              "firstRange": "in",
              "secondRange": "out",
              "first": "spread",
              "second": "role",
            },
            "durationMs": 7000.0,
          },
        )
        let impact = Input.action(
          spread,
          shishio,
          Some({actionSequence: "AB", targetIndex: 1.0, targetCount: 2.0}),
        )
        let sibling = Input.action(spread, shishio, Some({actionSequence: "AB"}))
        let followup = omit == "first vortex impact" ? [] : run.log(13000.0, impact).alerts
        let duplicate = omit == "first vortex impact" ? [] : run.log(13001.0, sibling).alerts
        equal(duplicate, [])
        equal(run.log(17000.0, Input.action(stack, shishio, None)).alerts, [])
        equal(run.failures, [])
        followup
      }
      let expected = [{"messageKey": "vortexFollowup", "values": {"range": "out", "group": "role"}}]
      partial(replay(""), expected)
      partial(replay("earlier wail"), expected)
      equal(replay("first vortex impact"), [])
    },
  )
)

check("another-mount-rokkon", "uses the configured role-priority alternative for Wailing", () => {
  let run = createRun(
    ~options=dict{"ew-dungeon-another-mount-rokkon.stackOrder": "rolesPartners"},
    (),
  )
  roster(run)->ignore
  run.log(1000.0, Input.cast("8417", shishio, None, None))->ignore
  wailEffects(run, 1500.0, healer, 6.0)->ignore
  partial(
    at(run.tick(2000.0).alerts, 0),
    someObject({"messageKey": "groupSequence", "values": {"first": "partner", "second": "spread"}}),
  )
})

[(false, "851B"), (true, "8546")]->Array.forEach(((hard, tower)) =>
  check(
    "another-mount-rokkon",
    `previews the next numbered tower and counts mixed 21/22 effects once in difficulty ${Bool.toString(
        hard,
      )}`,
    () => {
      let run = createRun(~hard, ())
      run.log(1000.0, Input.gain("E11", gorai, healer, None, None))->ignore
      run.log(1250.0, Input.gain("E0E", gorai, tank, None, None))->ignore
      run.log(1500.0, Input.gain("E13", gorai, tank, None, None))->ignore
      run.log(1750.0, Input.gain("E10", gorai, tank, None, None))->ignore
      partial(
        run.log(2000.0, Input.cast("8518", gorai, None, Some({castTimeSeconds: 5.0}))).alerts,
        [{"messageKey": "tetherThenTower", "values": {"color": "orange", "num": 1.0, "next": 2.0}}],
      )
      partial(
        run.log(
          19100.0,
          Input.action(
            tower,
            gorai,
            Some({actionSequence: "AA", targetIndex: 1.0, targetCount: 3.0}),
          ),
        ).alerts,
        [{"messageKey": "coloredTower", "values": {"color": "orange", "num": 2.0}}],
      )
      equal(run.log(19101.0, Input.action(tower, gorai, Some({actionSequence: "00AA"}))).alerts, [])
      partial(
        run.log(25100.0, Input.action(tower, gorai, Some({actionSequence: "AB"}))).alerts,
        [{"messageKey": "coloredTower", "values": {"color": "blue", "num": 3.0}}],
      )
      equal(
        run.log(
          25101.0,
          Input.action(
            tower,
            gorai,
            Some({actionSequence: "AA", targetIndex: 2.0, targetCount: 3.0}),
          ),
        ).alerts,
        [],
      )
      partial(
        run.log(31100.0, Input.action(tower, gorai, None)).alerts,
        [{"messageKey": "coloredTower", "values": {"color": "orange", "num": 4.0}}],
      )
    },
  )
)

[(false, "85B0", "85C1"), (true, "85E4", "85F5")]->Array.forEach(((hard, first, second)) =>
  check(
    "another-mount-rokkon",
    `previews and consumes the Triple Kasumi sequence in difficulty ${Bool.toString(hard)}`,
    () => {
      let run = createRun(~hard, ())
      partial(
        run.log(1000.0, Input.gain("B9A", moko, moko, Some("24C"), None)).alerts,
        [{"messageKey": "kasumiOpening", "values": {"direction": "back", "color": "red"}}],
      )
      partial(
        run.log(1250.0, Input.gain("B9A", moko, moko, Some("253"), None)).alerts,
        [{"messageKey": "kasumiPreview", "values": {"direction": "right", "color": "blue"}}],
      )
      partial(
        run.log(1500.0, Input.gain("B9A", moko, moko, Some("252"), None)).alerts,
        [
          {
            "messageKey": "kasumiSequence",
            "values": {"direction": "back", "secondDirection": "right", "thirdDirection": "front"},
          },
        ],
      )
      partial(
        run.log(
          2500.0,
          Input.action(
            first,
            moko,
            Some({actionSequence: "41", targetIndex: 1.0, targetCount: 2.0}),
          ),
        ).alerts,
        [{"messageKey": "kasumiFollowup", "values": {"direction": "right", "color": "blue"}}],
      )
      equal(
        run.log(
          3600.0,
          Input.action(
            first,
            moko,
            Some({actionSequence: "41", targetIndex: 0.0, targetCount: 2.0}),
          ),
        ).alerts,
        [],
      )
      partial(
        run.log(4000.0, Input.action(second, moko, None)).alerts,
        [{"messageKey": "kasumiFollowup", "values": {"direction": "front", "color": "blue"}}],
      )
    },
  )
)

[(false, "851B"), (true, "8546")]->Array.forEach(((hard, tower)) =>
  check(
    "another-mount-rokkon",
    `does not shift Gorai's scheduled towers when Burst 1 is missing in difficulty ${Bool.toString(
        hard,
      )}`,
    () => {
      let run = createRun(~hard, ())
      run.log(1000.0, Input.gain("E11", gorai, healer, None, None))->ignore
      run.log(1250.0, Input.gain("E0E", gorai, healer, None, None))->ignore
      run.log(1500.0, Input.gain("E13", gorai, tank, None, None))->ignore
      run.log(1750.0, Input.gain("E10", gorai, healer, None, None))->ignore
      run.log(2000.0, Input.cast("8518", gorai, None, Some({castTimeSeconds: 5.0})))->ignore
      partial(
        run.log(25100.0, Input.action(tower, gorai, None)).alerts,
        [{"messageKey": "coloredTower", "values": {"color": "blue", "num": 3.0}}],
      )
    },
  )
)

[(false, "85B0", "85C1"), (true, "85E4", "85F5")]->Array.forEach(((hard, opening, followup)) =>
  check(
    "another-mount-rokkon",
    `withholds the next Kasumi direction when a later status is missing in difficulty ${Bool.toString(
        hard,
      )}`,
    () => {
      let replay = omit => {
        let run = createRun(~hard, ())
        run.log(1000.0, Input.gain("B9A", moko, moko, Some("24C"), None))->ignore
        if omit == "third" {
          run.log(1250.0, Input.gain("B9A", moko, moko, Some("24D"), None))->ignore
        } else {
          run.log(1500.0, Input.gain("B9A", moko, moko, Some("253"), None))->ignore
        }
        equal(run.log(2500.0, Input.action(opening, moko, None)).alerts, [])
        equal(run.log(8500.0, Input.action(followup, moko, None)).alerts, [])
      }
      replay("second")->ignore
      replay("third")->ignore
    },
  )
)

check(
  "another-mount-rokkon",
  "identifies both remaining Kasumi slashes when the observed opening matches neither preview",
  () => {
    let run = createRun()
    run.log(1250.0, Input.gain("B9A", moko, moko, Some("24D"), None))->ignore
    run.log(1500.0, Input.gain("B9A", moko, moko, Some("253"), None))->ignore
    partial(
      run.log(2500.0, Input.action("85B0", moko, None)).alerts,
      [{"messageKey": "kasumiFollowup", "values": {"direction": "left", "color": "red"}}],
    )
    partial(
      run.log(5500.0, Input.action("85B5", moko, None)).alerts,
      [{"messageKey": "kasumiFollowup", "values": {"direction": "right", "color": "blue"}}],
    )
    equal(run.log(8500.0, Input.action("85C1", moko, None)).alerts, [])
  },
)

[(false, "85B0", "85B5", "85C1"), (true, "85E4", "85E9", "85F5")]->Array.forEach(((
  hard,
  opening,
  second,
  third,
)) =>
  check(
    "another-mount-rokkon",
    `recovers the next Kasumi slash from a short impact in difficulty ${Bool.toString(hard)}`,
    () => {
      let replay = (omitOpening, omitSecond) => {
        let run = createRun(~hard, ())
        run.log(1000.0, "SystemLogMessage 29:00:7DC:00:10FA:00")->ignore
        run.log(30500.0, Input.gain("B9A", moko, moko, Some("24C"), None))->ignore
        run.log(30600.0, Input.gain("B9A", moko, moko, Some("24D"), None))->ignore
        run.log(30700.0, Input.gain("B9A", moko, moko, Some("253"), None))->ignore
        run.log(31600.0, Input.cast(opening, moko, None, Some({castTimeSeconds: 5.0})))->ignore
        let firstImpact = omitOpening
          ? []
          : run.log(36600.0, Input.action(opening, moko, None)).alerts
        let actionSequence = "90000003"
        let secondImpact = omitSecond
          ? []
          : run.log(
              39600.0,
              Input.action(second, moko, Some({actionSequence: actionSequence})),
            ).alerts
        let duplicate = Input.action(
          second,
          moko,
          Some({actionSequence, targetIndex: 1.0, targetCount: 2.0}),
        )
        let duplicateImpact = omitSecond ? [] : run.log(39601.0, duplicate).alerts
        let lastImpact = run.log(42600.0, Input.action(third, moko, None)).alerts
        {
          "firstImpact": firstImpact,
          "secondImpact": secondImpact,
          "duplicateImpact": duplicateImpact,
          "lastImpact": lastImpact,
        }
      }
      let firstWarning = [
        {"messageKey": "kasumiFollowup", "values": {"direction": "left", "color": "red"}},
      ]
      let secondWarning = [
        {"messageKey": "kasumiFollowup", "values": {"direction": "right", "color": "blue"}},
      ]
      [(false, false), (true, false), (true, true), (false, true)]->Array.forEach(
        ((omitOpening, omitSecond)) => {
          partial(
            replay(omitOpening, omitSecond),
            {
              "firstImpact": omitOpening ? [] : firstWarning,
              "secondImpact": omitSecond ? [] : secondWarning,
              "duplicateImpact": [],
              "lastImpact": [],
            },
          )
        },
      )
    },
  )
)

let shadowTether = (shadow: Input.actor, target: Input.actor) => {
  `Tether 23:${Driver.text(shadow.id)}:${Driver.text(shadow.name)}:${Driver.text(
      target.id,
    )}:${Driver.text(target.name)}:0000:0000:0011:0000:0000:0000`
}
check(
  "another-mount-rokkon",
  "does not infer a bait assignment from one other Iai-giri tether",
  () => {
    let run = createRun()
    let left: Input.actor = {id: "40000011", name: "Moko's Shadow"}
    let right: Input.actor = {id: "40000012", name: "Moko's Shadow"}
    run.log(1000.0, Input.cast("85C8", left, None, None))->ignore
    run.log(1500.0, shadowTether(left, healer))->ignore
    equal(run.log(5000.0, Input.cast("85D8", moko, None, None)).alerts, [])
    run.log(6000.0, shadowTether(right, tank))->ignore
    partial(
      run.log(7000.0, Input.cast("85D8", moko, None, None)).alerts,
      [{"messageKey": "tetherNear"}],
    )
  },
)

[
  ("85D8", tank, "tetherNear"),
  ("85D8", melee, "baitFar"),
  ("85D9", tank, "tetherFar"),
  ("85D9", melee, "baitNear"),
]->Array.forEach(((ability, target, expected)) =>
  check("another-mount-rokkon", `calls ${expected} for Moko's ${ability}`, () => {
    let run = createRun()
    let left: Input.actor = {id: "40000011", name: "Moko's Shadow"}
    let right: Input.actor = {id: "40000012", name: "Moko's Shadow"}
    run.log(1000.0, Input.cast("85C8", left, None, None))->ignore
    run.log(1500.0, shadowTether(left, healer))->ignore
    run.log(1600.0, shadowTether(right, target))->ignore
    partial(
      run.log(5000.0, Input.cast(ability, moko, None, None)).alerts,
      [{"messageKey": expected}],
    )
  })
)

[false, true]->Array.forEach(hard =>
  check(
    "another-mount-rokkon",
    `keeps Fleeting and Double Iai-giri separate in difficulty ${Bool.toString(hard)}`,
    () => {
      let run = createRun(~hard, ())
      let shadow: Input.actor = {id: "40000011", name: "Moko's Shadow"}
      run.log(104100.0, Input.cast("85C2", moko, None, Some({castTimeSeconds: 4.0})))->ignore
      run.log(105500.0, Input.gain("B9A", moko, moko, Some("249"), None))->ignore
      run.log(105600.0, shadowTether(moko, tank))->ignore
      partial(
        run.tick(106100.0).alerts,
        [{"messageKey": "tetherOnYou", "values": {"direction": "left"}}],
      )
      run.log(150200.0, Input.cast("85C8", shadow, None, Some({castTimeSeconds: 4.0})))->ignore
      run.log(151600.0, Input.gain("B9A", shadow, shadow, Some("249"), None))->ignore
      run.log(151700.0, shadowTether(shadow, tank))->ignore
      equal(run.tick(152200.0).alerts, [])
      let otherShadow: Input.actor = {id: "40000012", name: "Moko's Shadow"}
      run.log(171950.0, Input.gain("B9A", otherShadow, otherShadow, Some("24B"), None))->ignore
      run.log(172000.0, shadowTether(otherShadow, healer))->ignore
      equal(run.tick(172500.0).alerts, [])
    },
  )
)

[(false, "83F9", "83FA"), (true, "8420", "8421")]->Array.forEach(((hard, opening, next)) =>
  check("another-mount-rokkon", `counts Smokeater executions and restarts on ${opening}`, () => {
    let run = createRun(~hard, ())
    let hit = (id, actionSequence) =>
      Input.action(id, shishio, Some({actionSequence: actionSequence}))
    partial(
      run.log(100.0, hit(opening, "A1")).alerts,
      [{"messageKey": "number", "values": {"num": 1}}],
    )
    partial(
      run.log(200.0, hit(next, "A2")).alerts,
      [{"messageKey": "number", "values": {"num": 2}}],
    )
    equal(run.log(300.0, hit(next, "0000a2")).alerts, [])
    partial(
      run.log(400.0, hit(opening, "A3")).alerts,
      [{"messageKey": "number", "values": {"num": 1}}],
    )
  })
)

check("another-mount-rokkon", "replaces only the retethered shadow's target", () => {
  let run = createRun()
  let tether = (id, target: Input.actor) =>
    `Tether 23:${id}:Moko's Shadow:${target.id}:${target.name}:0000:0000:0011:0:0:0`
  run.log(100.0, tether("40000010", tank))->ignore
  run.log(200.0, tether("40000011", melee))->ignore
  run.log(300.0, tether("40000010", healer))->ignore
  partial(
    run.session.sharedState,
    {
      "shadow": {
        "tethers": [
          {"sourceId": "40000011", "targetId": melee.id},
          {"sourceId": "40000010", "targetId": healer.id},
        ],
      },
    },
  )
})

[("5E", "global.dirNE"), ("257", "northSouth")]->Array.forEach(((count, expected)) => {
  let soldier: Input.actor = {id: "40000011", name: "Moko's Shadow"}
  let add = "261 105:Add:40000011"
  let observe = replace => {
    let run = createRun()
    run.log(100.0, add)->ignore
    let request = run.request(
      Some(run.log(200.0, Input.gain("808", moko, soldier, Some(count), None))),
    )
    if replace {
      run.log(210.0, "261 105:Remove:40000011")->ignore
      run.log(220.0, add)->ignore
      run.log(230.0, "271 10F:40000011:0:00:00:-210:0:0")->ignore
    }
    run.reply(
      240.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: soldier.id, sampledAtMs: 205.0, x: -190.0, y: 0.0}],
      }),
    )
  }
  check("another-mount-rokkon", `uses the original shadow's position for ${count}`, () => {
    partial(observe(false).alerts, [{"messageKey": expected}])
  })
  check("another-mount-rokkon", `rejects a replaced shadow during the ${count} query`, () => {
    let result = observe(true)
    equal(result.alerts, [])
    equal(result.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"), true)
  })
})

check("another-mount-rokkon", "locks the first two distinct Haunting Thrall targets", () => {
  let run = createRun()
  let mark = (target: Input.actor) =>
    `TargetIcon 1B:${target.id}:${target.name}:0000:0000:01D8:0000:0000:0000`
  run.log(100.0, mark(tank))->ignore
  equal(run.log(200.0, mark(tank)).alerts, [])
  partial(run.log(300.0, mark(melee)).alerts, [{"messageKey": "ghost.spread"}])
  equal(run.log(400.0, mark(healer)).alerts, [])
})

let observeStackFirst = (run: Driver.driver, source, stack, spread) => {
  run.log(1000.0, Input.gain(stack, source, tank, Some("00"), Some(8.0)))->ignore
  run.log(1100.0, Input.gain(stack, source, healer, Some("00"), Some(8.0)))->ignore
  run.log(1200.0, Input.gain(spread, source, ranged, Some("00"), Some(13.0)))->ignore
  partial(
    EncounterScenario.at(run.tick(1500.0).alerts, 0),
    {"messageKey": "groupSequence", "values": {"second": "spread"}},
  )
}

check("another-mount-rokkon", "a new Sparks round retires the previous unspent follow-up", () => {
  let run = createRun()
  let sparks = Input.cast("8503", gorai, None, None)
  run.log(100.0, sparks)->ignore
  run.log(900.0, sparks)->ignore
  observeStackFirst(run, gorai, "E17", "E18")
  run.log(14000.0, sparks)->ignore
  equal(run.log(15000.0, Input.action("8505", gorai, None)).alerts, [])
})

check(
  "another-mount-rokkon",
  "spends Invocation once even if the other impact arrives later",
  () => {
    let run = createRun()
    observeStackFirst(run, moko, "E1B", "E1A")
    partial(
      run.log(9000.0, Input.action("85DC", moko, None)).alerts,
      [{"messageKey": "group.spread"}],
    )
    equal(run.log(14000.0, Input.action("85DD", moko, None)).alerts, [])
  },
)

check(
  "another-mount-rokkon",
  "Malformed ignores fourth tower effects before the three numbered assignments",
  () => {
    let run = createRun()
    run.log(1000.0, Input.gain("E0D", gorai, tank, None, None))->ignore
    run.log(2000.0, Input.cast("8518", gorai, None, Some({castTimeSeconds: 5.0})))->ignore
    let gain = (time, id) => run.log(time, Input.gain(id, gorai, tank, None, None))->ignore
    gain(30000.0, "E10")
    gain(30010.0, "E14")
    gain(30100.0, "E13")
    gain(30200.0, "E0D")
    gain(30300.0, "E0E")
    equal(run.tick(30500.0).alerts, [])
    let alerts = run.tick(30600.0).alerts
    partial(alerts, [{"messageKey": "malformedOrder"}, {"messageKey": "malformedPartner"}])
    partial(
      alerts->Array.get(0)->Option.getOrThrow,
      {
        "values": {"first": "orange", "second": "orange", "third": "blue"},
      },
    )
  },
)
