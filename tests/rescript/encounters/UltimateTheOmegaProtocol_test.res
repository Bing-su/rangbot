open EncounterTimelineScenario
@module("$project/src/content/encounters/06-ew/ultimates/the-omega-protocol/timeline.kdl?raw")
external timeline: string = "default"
let omega: Input.actor = {id: "40000001", name: "Omega"}
let omegaM: Input.actor = {id: "40000002", name: "Omega-M"}
let alphaOmega: Input.actor = {id: "40000003", name: "Alpha Omega"}
let player: Input.actor = {id: "10000001", name: "Player"}
let entry = registration("ew-ultimate-the-omega-protocol")
let start = () => {
  let run = createDriver(entry, "top", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "462", "elapsedMs": 0.0}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "playerId": player.id,
      "job": JobIds.jobIds.whm->Int.toFloat,
      "elapsedMs": 1.0,
    }),
  )->ignore
  run
}
let memory = (id, baseId, weapon, x, y) =>
  `261|2025-06-25T10:10:10.0000000+00:00|Add|${id}|Omega|TOP clone|BNpcID|${baseId}|WeaponId|${Driver.text(
      weapon,
    )}|PosX|${Driver.text(x)}|PosY|${Driver.text(y)}|abcdef0123456789`
let sniperTarget = (index): Input.actor => {
  {id: `1000000${Driver.text(index)}`, name: `Player ${Driver.text(index)}`}
}
[
  (
    "own spread marked",
    [1.0, 2.0, 3.0, 4.0],
    [5.0, 6.0],
    [someObject({"messageKey": "global.spread"})],
    None,
  ),
  ("own spread missing", [2.0, 3.0, 4.0], [5.0, 6.0], [], None),
  (
    "confirmed unmarked",
    [2.0, 3.0, 4.0, 5.0],
    [6.0, 7.0],
    [
      someObject({
        "messageKey": "unmarkedSniperStack",
        "values": {"first": "Player 6", "second": "Player 7"},
      }),
      someObject({"messageKey": "sniperStackPartner", "values": {"player": "Player 8"}}),
    ],
    None,
  ),
  (
    "confirmed unmarked with padded roster IDs",
    [2.0, 3.0, 4.0, 5.0],
    [6.0, 7.0],
    [
      someObject({
        "messageKey": "unmarkedSniperStack",
        "values": {"first": "Player 6", "second": "Player 7"},
      }),
      someObject({"messageKey": "sniperStackPartner", "values": {"player": "Player 8"}}),
    ],
    Some("00"),
  ),
  (
    "confirmed stack with an unrelated omission",
    [2.0, 3.0, 4.0],
    [1.0, 6.0],
    [
      someObject({"messageKey": "global.stackMarker"}),
      someObject({"messageKey": "sniperStackPartner", "values": {"player": "Player 6"}}),
    ],
    None,
  ),
]->Array.forEach(((name, spread, stack, expected, padding)) =>
  check(
    "the-omega-protocol",
    `uses Sniper Cannon data at the stack deadline (${Driver.text(name)})`,
    () => {
      let run = start()
      let idPadding = padding->Option.getOr("")
      run.next(
        Driver.wire({
          "kind": "overlayEvent",
          "elapsedMs": 2.0,
          "payload": Driver.json({
            "type": "PartyChanged",
            "party": Array.fromInitializer(
              ~length=8,
              ordinal => {
                let index = Int.toFloat(ordinal)

                let actor = sniperTarget(index +. 1.0)
                {
                  "id": `${idPadding}${actor.id}`,
                  "name": actor.name,
                  "job": JobIds.jobIds.whm->Int.toFloat,
                  "worldId": 0.0,
                  "level": 90.0,
                  "flags": 1.0,
                  "inParty": true,
                  "contentId": 0.0,
                  "objectId": Float.parseInt(actor.id, ~radix=16),
                  "territoryType": 1122.0,
                  "partyType": "Party",
                }
              },
            ),
            "partyInfo": {
              "allianceFlags": 0.0,
              "currentPartyFlags": 0.0,
              "memberCount": 8.0,
              "partyId": 0.0,
              "partyId_2": 0.0,
              "partyLeaderIndex": 0.0,
            },
          }),
        }),
      )->ignore
      run.log(243000.0, Input.action("7B13", omega, None))->ignore
      spread->Array.forEach(
        index => {
          run.log(256000.0, Input.gain("D61", omega, sniperTarget(index), None, None))->ignore
        },
      )
      stack->Array.forEach(
        index => {
          run.log(256010.0, Input.gain("D62", omega, sniperTarget(index), None, None))->ignore
        },
      )
      equal(run.tick(256509.0).alerts, [])
      run.tick(256510.0)->ignore
      partial(run.alerts, expected)
    },
  )
)

check(
  "the-omega-protocol",
  "uses six independent phase origins and the recovery cast at the original offset",
  () => {
    let idle = createTimeline(readDocument(timeline))
    let frame = TimelineReplay.advance(
      idle,
      100.0,
      Some("InCombat"),
      Some(dict{"inGameCombat": "1", "isGameEntering": "1"}),
    )
    equal(frame.TimelineState.phaseId, Some("beetle/main"))
    let frame = TimelineReplay.advance(
      frame,
      132000.0,
      Some("MapEffect"),
      Some(dict{"flags": "00020001", "location": "0A"}),
    )
    equal(frame.TimelineState.phaseId, Some("party-synergy/main"))
    let frame = TimelineReplay.advance(
      frame,
      243000.0,
      Some("Ability"),
      Some(dict{"id": "7B13", "source": "Omega"}),
    )
    equal(frame.TimelineState.phaseId, Some("hello-world/main"))
    let frame = TimelineReplay.advance(
      frame,
      431000.0,
      Some("Ability"),
      Some(dict{"id": "7B47", "source": "Omega"}),
    )
    equal(frame.TimelineState.phaseId, Some("blue-screen/main"))
    let frame = TimelineReplay.advance(
      frame,
      502000.0,
      Some("Ability"),
      Some(dict{"id": "7B7C", "source": "Omega"}),
    )
    equal(frame.TimelineState.phaseId, Some("run-dynamis/main"))
    let frame = TimelineReplay.advance(
      frame,
      860000.0,
      Some("Ability"),
      Some(dict{"id": "7F72", "source": "Omega-F"}),
    )
    equal(frame.TimelineState.phaseId, Some("alpha-omega/main"))
    let late = TimelineReplay.advance(
      idle,
      50000.0,
      Some("StartsUsing"),
      Some(dict{"id": "7B40", "source": "Omega"}),
    )
    equal(late.TimelineState.phaseId, Some("party-synergy/main"))
    partial(
      EncounterScenario.at(
        TimelineRuntime.project(late, {horizonMs: 15000.0, maxRows: 4.0}).rows,
        0,
      ),
      {"eventId": "party-synergy/main/firewall-2064", "remainingMs": 3000.0},
    )
  },
)

check(
  "the-omega-protocol",
  "advances each Blaster once across 21/22 and uses the opposite-order tether",
  () => {
    let run = start()
    run.log(100.0, Input.cast("7B03", omega, None, None))->ignore
    run.log(200.0, Input.gain("BBC", omega, player, Some("00"), Some(30.0)))->ignore
    partial(
      run.tick(700.0).alerts,
      [{"messageKey": "inLineUnknown", "dueMs": 700.0, "values": {"number": 1.0}}],
    )
    partial(
      run.log(1000.0, Input.cast("7B07", omega, None, None)).alerts,
      [
        {
          "messageKey": "blasterTower",
          "severity": "alert",
          "values": {"number": 1.0},
          "durationMs": 7000.0,
        },
      ],
    )
    partial(
      run.log(10000.0, Input.action("7B08", omega, Some({actionSequence: "104"}))).alerts,
      [{"messageKey": "round", "severity": "info", "values": {"number": 2.0}}],
    )
    equal(
      run.log(
        10001.0,
        Input.action(
          "7B08",
          omega,
          Some({actionSequence: "104", targetIndex: 1.0, targetCount: 2.0}),
        ),
      ).alerts,
      [],
    )
    partial(
      run.log(
        19000.0,
        Input.action(
          "7B08",
          omega,
          Some({actionSequence: "205", targetIndex: 1.0, targetCount: 2.0}),
        ),
      ).alerts,
      [
        {
          "messageKey": "blasterTether",
          "severity": "alert",
          "values": {"number": 3.0},
          "durationMs": 7000.0,
        },
      ],
    )
    equal(
      run.log(
        19001.0,
        Input.action(
          "7B08",
          omega,
          Some({actionSequence: "104", targetIndex: 2.0, targetCount: 3.0}),
        ),
      ).alerts,
      [],
    )
  },
)

check(
  "the-omega-protocol",
  "uses phase and effect duration for Omega Near and Distant warnings",
  () => {
    let run = start()
    run.log(1000.0, Input.cast("8015", omegaM, None, None))->ignore
    run.log(2000.0, Input.gain("D72", omega, player, Some("00"), Some(32.0)))->ignore
    run.log(2400.0, Input.gain("D73", omega, player, Some("00"), Some(50.0)))->ignore
    equal(run.tick(21999.0).alerts, [])
    partial(run.tick(22000.0).alerts, [{"messageKey": "trio.near", "durationMs": 8000.0}])
    equal(run.tick(37399.0).alerts, [])
    partial(run.tick(37400.0).alerts, [{"messageKey": "trio.distant", "durationMs": 8000.0}])
  },
)

check("the-omega-protocol", "labels the opposite-color Hello World tower as a stack", () => {
  let run = start()
  let second: Input.actor = {id: "10000002", name: "Second"}
  let third: Input.actor = {id: "10000003", name: "Third"}
  run.log(100.0, Input.gain("D6D", omega, second, Some("00"), Some(12.0)))->ignore
  run.log(110.0, Input.gain("D6D", omega, third, Some("00"), Some(12.0)))->ignore
  run.log(120.0, Input.gain("D6E", omega, second, Some("00"), Some(12.0)))->ignore
  run.log(130.0, Input.gain("D6E", omega, third, Some("00"), Some(12.0)))->ignore
  partial(
    run.tick(600.0).alerts,
    [{"messageKey": "defamation.red", "severity": "info", "dueMs": 600.0}],
  )
  run.log(700.0, Input.gain("D65", omega, player, Some("00"), Some(27.0)))->ignore
  partial(
    run.log(710.0, Input.cast("7B6F", omega, None, None)).alerts,
    [{"messageKey": "towerStack", "severity": "info", "values": {"color": "blue"}}],
  )
})

check(
  "the-omega-protocol",
  "withholds the Latent Defect tower mechanic when Defamation color is unknown",
  () => {
    let run = start()
    let other: Input.actor = {id: "10000002", name: "Other"}
    run.log(414500.0, Input.action("7B13", omega, None))->ignore
    run.log(450000.0, Input.gain("D6E", omega, player, None, None))->ignore
    run.log(450010.0, Input.gain("D6E", omega, other, None, None))->ignore
    run.log(455000.0, Input.gain("DC6", omega, player, None, None))->ignore
    let cast = run.log(455400.0, Input.cast("7B6F", omega, None, None))
    equal(cast.alerts, [])
    contains(cast.ruleTrace, someObject({"reason": "insufficientEvidence"}))
  },
)

check(
  "the-omega-protocol",
  "stops giving Latent Defect tower orders to a player who passed Rot",
  () => {
    let run = start()
    let other: Input.actor = {id: "10000002", name: "Other"}
    run.log(414500.0, Input.action("7B13", omega, None))->ignore
    run.log(441400.0, Input.gain("D6D", omega, other, Some("00"), Some(12.0)))->ignore
    run.log(441410.0, Input.gain("D6E", omega, other, Some("00"), Some(12.0)))->ignore
    run.log(455000.0, Input.gain("DC6", omega, player, Some("00"), Some(27.0)))->ignore
    partial(
      run.log(455400.0, Input.cast("7B6F", omega, None, None)).alerts,
      [{"messageKey": "towerDefamation", "values": {"color": "red"}}],
    )
    run.log(464400.0, Input.action("7B6F", omega, None))->ignore
    run.log(
      468100.0,
      `StatusRemove 1E:DC6:Effect:0.00:${Driver.text(omega.id)}:${Driver.text(
          omega.name,
        )}:${Driver.text(player.id)}:${Driver.text(player.name)}:00:50000:50000`,
    )->ignore
    run.log(468101.0, Input.gain("DC6", omega, other, Some("00"), Some(27.0)))->ignore
    equal(run.log(476400.0, Input.cast("7B6F", omega, None, None)).alerts, [])
    equal(run.tick(479000.0).alerts, [])
  },
)

[("3D62", "3D63"), ("003d62", "0003D63")]->Array.forEach(((firstClone, secondClone)) =>
  check(
    "the-omega-protocol",
    `uses living Party Synergy clones ${firstClone} and ${secondClone} at the settled deadline`,
    () => {
      let run = start()
      run.log(100.0, Input.cast("7B40", omega, None, None))->ignore
      let (first, late) = Input.twoTargetRows("7B3E", omega, "7B31")
      run.log(1000.0, first)->ignore
      run.log(2000.0, memory("40000015", firstClone, 4.0, 105.0, 90.0))->ignore
      run.log(2010.0, memory("40000016", secondClone, 3.0, 95.0, 110.0))->ignore
      run.log(2100.0, late)->ignore
      equal(run.tick(6499.0).alerts, [])
      partial(
        run.tick(6500.0).alerts,
        [{"messageKey": "blizzardStrength", "severity": "alert", "dueMs": 6500.0}],
      )
      equal(run.tick(7600.0).alerts, [])
    },
  )
)

check(
  "the-omega-protocol",
  "resolves Omega clone weapons, dodge rotation, and arrival reminder",
  () => {
    let run = start()
    run.log(1000.0, Input.cast("8015", omegaM, None, None))->ignore
    run.log(1500.0, Input.action("8015", omegaM, None))->ignore
    run.log(1580.0, memory("40000015", "3D69", 3.0, 107.0, 93.0))->ignore
    run.log(1600.0, memory("40000016", "3D6A", 4.0, 93.0, 107.0))->ignore
    run.log(1620.0, memory("40000012", "3D69", 2.0, 93.0, 107.0))->ignore
    run.log(1640.0, memory("40000013", "3D6A", 3.0, 107.0, 93.0))->ignore
    partial(
      run.tick(5500.0).alerts,
      [
        {
          "messageKey": "omegaPreSafe",
          "values": {"distance": "close", "northSouth": "S", "eastWest": "W"},
        },
      ],
    )
    partial(
      run.log(6000.0, Input.cast("7B9B", omega, Some(player), Some({castTimeSeconds: 6.0}))).alerts,
      [
        {
          "messageKey": "omegaSafe",
          "values": {
            "firstDistance": "close",
            "firstDirection": "W",
            "secondDistance": "far",
            "secondDirection": "S",
            "rotation": "right",
          },
        },
      ],
    )
    equal(run.tick(11999.0).alerts, [])
    partial(
      run.tick(12000.0).alerts,
      [
        {
          "messageKey": "omegaSafeReminder",
          "values": {"distance": "far", "direction": "S", "rotation": "right"},
        },
      ],
    )
  },
)

check("the-omega-protocol", "calls inside first for two Cosmo Arrow casters within 100ms", () => {
  let run = start()
  run.log(100.0, Input.cast("7BA3", omega, None, None))->ignore
  run.log(170.0, Input.cast("7BA3", alphaOmega, None, None))->ignore
  equal(run.tick(199.0).alerts, [])
  partial(
    run.tick(200.0).alerts,
    [{"messageKey": "arrowInFirst", "severity": "info", "durationMs": 7000.0}],
  )
})

[false, true]->Array.forEach(omitLast =>
  check(
    "the-omega-protocol",
    `opens a fresh Cosmo Arrow round with the previous last dodge omitted: ${Driver.text(
        omitLast,
      )}`,
    () => {
      let run = start()
      run.log(1182200.0, Input.action("7BA2", alphaOmega, None))->ignore
      run.log(1182230.0, Input.cast("7BA3", alphaOmega, None, None))->ignore
      run.log(1182270.0, Input.cast("7BA3", omega, None, None))->ignore
      partial(run.tick(1182330.0).alerts, [{"messageKey": "arrowInFirst"}])
      run.log(1187300.0, Input.action("7BA3", alphaOmega, None))->ignore
      let dodges = omitLast ? 5.0 : 6.0
      for roundIndex in 0 to Int.fromFloat(dodges) - 1 {
        let index = Int.toFloat(roundIndex)
        run.log(1188800.0 +. index *. 1350.0, Input.action("7BA4", alphaOmega, None))->ignore
      }
      run.log(1258650.0, Input.cast("7BA3", alphaOmega, None, None))->ignore
      run.log(1258700.0, Input.action("7BA2", alphaOmega, None))->ignore
      equal(run.tick(1258749.0).alerts, [])
      partial(run.tick(1258750.0).alerts, [{"messageKey": "arrowOutFirst"}])
      partial(
        run.log(1263700.0, Input.action("7BA3", alphaOmega, None)).alerts,
        [{"messageKey": "arrowOutWait"}],
      )
    },
  )
)

[0.0, 1.0, 2.0]->Array.forEach(omitted =>
  check(
    "the-omega-protocol",
    `uses the second Unlimited Wave Cannon's flare positions with ${Driver.text(
        omitted,
      )} previous casts omitted`,
    () => {
      let run = start()
      let flare = index => {...alphaOmega, id: `400000${Driver.text(index)}`}
      let first = [flare(20.0), flare(21.0), flare(22.0), flare(23.0)]
      run.log(1210000.0, Input.cast("7BAC", alphaOmega, None, None))->ignore
      run.log(1210200.0, Input.cast("7BAD", EncounterScenario.at(first, 0), None, None))->ignore
      run.log(1211200.0, Input.cast("7BAD", EncounterScenario.at(first, 1), None, None))->ignore
      let firstQuery = run.request(Some(run.tick(1211500.0)))
      partial(firstQuery, {"actorIds": ["40000020", "40000021"]})
      partial(
        run.reply(
          1211510.0,
          firstQuery,
          PositionQuery.Positions({
            positions: [
              {actorId: "40000020", sampledAtMs: 1211510.0, x: 100.0, y: 76.0},
              {actorId: "40000021", sampledAtMs: 1211510.0, x: 124.0, y: 100.0},
            ],
          }),
        ).alerts,
        [{"messageKey": "flareDodge", "values": {"start": "NW", "rotation": "clockwise"}}],
      )
      first
      ->Array.slice(~start=2, ~end=first->Array.length - Int.fromFloat(omitted))
      ->Array.forEachWithIndex(
        (caster, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(1212200.0 +. index *. 1000.0, Input.cast("7BAD", caster, None, None))->ignore
        },
      )
      run.log(1286300.0, Input.cast("7BAD", flare(25.0), None, None))->ignore
      partial(
        run.log(1286300.0, Input.cast("7BAC", alphaOmega, None, None)).alerts,
        [{"messageKey": "baitMiddle", "dueMs": 1286300.0}],
      )
      run.log(1286400.0, Input.cast("7BAD", flare(25.0), None, None))->ignore
      run.log(1287300.0, Input.cast("7BAD", flare(26.0), None, None))->ignore
      equal(run.tick(1287799.0).positionRequests, [])
      let secondQuery = run.request(Some(run.tick(1287800.0)))
      partial(secondQuery, {"actorIds": ["40000025", "40000026"]})
      partial(
        run.reply(
          1287810.0,
          secondQuery,
          PositionQuery.Positions({
            positions: [
              {actorId: "40000025", sampledAtMs: 1287810.0, x: 124.0, y: 100.0},
              {actorId: "40000026", sampledAtMs: 1287810.0, x: 100.0, y: 124.0},
            ],
          }),
        ).alerts,
        [{"messageKey": "flareDodge", "values": {"start": "NE", "rotation": "clockwise"}}],
      )
    },
  )
)

check(
  "the-omega-protocol",
  "keeps a pre-cast Omega clone when later memory only reports changed weapon",
  () => {
    let run = start()
    run.log(100.0, Input.cast("8014", omegaM, None, None))->ignore
    run.log(980.0, memory("40000015", "3D69", 3.0, 107.0, 93.0))->ignore
    run.log(990.0, memory("40000016", "3D6A", 0.0, 93.0, 107.0))->ignore
    run.log(1000.0, Input.cast("8015", omegaM, None, None))->ignore
    run.log(1500.0, Input.action("8015", omegaM, None))->ignore
    run.log(1600.0, memory("40000012", "3D69", 2.0, 93.0, 107.0))->ignore
    run.log(1640.0, memory("40000013", "3D6A", 3.0, 107.0, 93.0))->ignore
    run.log(
      4200.0,
      "261|2025-06-25T10:10:10.0000000+00:00|Change|40000016|WeaponId|4|abcdef0123456789",
    )->ignore
    partial(
      run.tick(5500.0).alerts,
      [
        {
          "messageKey": "omegaPreSafe",
          "values": {"distance": "close", "northSouth": "S", "eastWest": "W"},
        },
      ],
    )
    equal(run.failures, [])
  },
)

let omegaF: Input.actor = {id: "40000004", name: "Omega-F"}

check("the-omega-protocol", "retires Near and Distant reminders on Alpha Omega", () => {
  let run = start()
  run.log(1000.0, Input.cast("8015", omegaM, None, None))->ignore
  run.log(2000.0, Input.gain("D72", omega, player, Some("00"), Some(32.0)))->ignore
  run.log(2200.0, Input.gain("D73", omega, player, Some("00"), Some(50.0)))->ignore
  run.log(17000.0, Input.action("7F72", omegaF, None))->ignore
  equal(run.tick(22000.0).alerts, [])
  equal(run.tick(37200.0).alerts, [])
})

check("the-omega-protocol", "accepts distinct phase impacts and ignores a late earlier hit", () => {
  let run = start()
  run.log(100.0, Input.action("7B13", omega, None))->ignore
  run.log(1000.0, Input.action("7B47", omega, None))->ignore
  partial(run.session.sharedState, {"phase": "p4"})
  run.log(22000.0, Input.action("7B13", omega, None))->ignore
  partial(run.session.sharedState, {"phase": "p4"})
})

check(
  "the-omega-protocol",
  "recovers Omega from impact and keeps reminders across duplicate hits",
  () => {
    let run = start()
    run.log(1000.0, Input.action("8015", omegaM, None))->ignore
    run.log(2000.0, Input.gain("D72", omega, player, Some("00"), Some(32.0)))->ignore
    run.log(2100.0, Input.action("8015", omegaM, None))->ignore
    partial(run.tick(22000.0).alerts, [{"messageKey": "trio.near"}])
  },
)

check("the-omega-protocol", "does not query Sigma positions after Omega starts", () => {
  let run = start()
  run.log(100.0, Input.cast("8014", omegaM, None, None))->ignore
  run.log(200.0, Input.action("8014", omegaM, None))->ignore
  run.log(3000.0, Input.cast("8015", omegaM, None, None))->ignore
  equal(run.tick(5600.0).positionRequests, [])
})

check("the-omega-protocol", "requests Sigma positions when only the impact was observed", () => {
  let run = start()
  run.log(200.0, Input.action("8014", omegaM, None))->ignore
  equal(run.tick(5599.0).positionRequests, [])
  partial(run.tick(5600.0).positionRequests, [{"actorIds": ["40000002"]}])
})

check("the-omega-protocol", "only warns at the new deadline after picking up another Rot", () => {
  let run = start()
  run.log(100.0, Input.action("7B13", omega, None))->ignore
  run.log(1000.0, Input.gain("DC6", omega, player, Some("00"), Some(27.0)))->ignore
  run.log(14000.0, Input.gain("D65", omega, player, Some("00"), Some(27.0)))->ignore
  equal(run.tick(25000.0).alerts, [])
  partial(run.session.sharedState, {"helloWorld": {"bugRot": {"10000001": "blue"}}})
  partial(run.tick(38000.0).alerts, [{"messageKey": "global.spread", "dueMs": 38000.0}])
})

check("the-omega-protocol", "drops Rot spread after Blue Screen starts", () => {
  let run = start()
  run.log(100.0, Input.action("7B13", omega, None))->ignore
  run.log(1000.0, Input.gain("DC6", omega, player, Some("00"), Some(27.0)))->ignore
  run.log(23000.0, Input.action("7B47", omega, None))->ignore
  equal(run.tick(25000.0).alerts, [])
})

[true, false]->Array.forEach(advance =>
  check(
    "the-omega-protocol",
    `checks Optical Unit at delivery with phase advanced = ${Driver.text(advance)}`,
    () => {
      let run = start()
      run.log(100.0, "257 101:800375A9:00020001:01:00:0000")->ignore
      if advance {
        run.log(1000.0, Input.action("7B13", omega, None))->ignore
      }
      let frame = run.tick(5100.0)
      if advance {
        equal(frame.alerts, [])
      } else {
        partial(frame.alerts, [{"messageKey": "eyeLocation", "values": {"direction": "N"}}])
      }
    },
  )
)

check(
  "the-omega-protocol",
  "keeps a new local regression when the old remote tether disappears",
  () => {
    let run = start()
    run.log(100.0, Input.gain("DBC", omega, player, Some("00"), Some(20.0)))->ignore
    run.log(200.0, Input.gain("DCA", omega, player, Some("00"), Some(12.0)))->ignore
    run.log(300.0, Input.gain("DC9", omega, player, Some("00"), Some(12.0)))->ignore
    run.log(
      400.0,
      "StatusRemove 1E:DCA:Effect:0.00:40000001:Omega:10000001:Player:00:50000:50000",
    )->ignore
    equal(run.tick(6200.0).alerts, [])
    partial(run.tick(6300.0).alerts, [{"messageKey": "breakTether", "dueMs": 6300.0}])
  },
)

check("the-omega-protocol", "skips a cleared local regression and a removed Latent Defect", () => {
  let run = start()
  let other: Input.actor = {id: "10000002", name: "Other"}
  run.log(100.0, Input.gain("D6D", omega, other, Some("00"), Some(12.0)))->ignore
  run.log(110.0, Input.gain("D6E", omega, other, Some("00"), Some(12.0)))->ignore
  run.log(200.0, Input.gain("D71", omega, player, Some("00"), Some(15.0)))->ignore
  run.log(300.0, Input.gain("DBC", omega, player, Some("00"), Some(20.0)))->ignore
  run.log(400.0, Input.gain("DC9", omega, player, Some("00"), Some(12.0)))->ignore
  run.log(
    500.0,
    "StatusRemove 1E:D71:Effect:0.00:40000001:Omega:10000001:Player:00:50000:50000",
  )->ignore
  run.log(
    600.0,
    "StatusRemove 1E:DC9:Effect:0.00:40000001:Omega:10000001:Player:00:50000:50000",
  )->ignore
  partial(run.tick(601.0).alerts, [{"messageKey": "defamation.red"}])
  equal(run.tick(6450.0).alerts, [])
})

check(
  "the-omega-protocol",
  "counts Arrow dodges by execution even across the suppression boundary",
  () => {
    let run = start()
    run.log(100.0, Input.cast("7BA3", alphaOmega, None, None))->ignore
    run.log(170.0, Input.cast("7BA3", omega, None, None))->ignore
    partial(run.tick(200.0).alerts, [{"messageKey": "arrowInFirst"}])
    let (first, late) = Input.twoTargetRows("7BA4", alphaOmega, "AAAA")
    run.log(6000.0, first)->ignore
    equal(run.log(7100.0, late).alerts, [])
    partial(
      run.log(7350.0, Input.action("7BA4", alphaOmega, None)).alerts,
      [{"messageKey": "arrowOutWait"}],
    )
    equal(run.log(8700.0, Input.action("7BA4", alphaOmega, None)).alerts, [])
  },
)

check("top", "uses the first observed marker as Kyrios and retains its offset until wipe", () => {
  let run = start()
  let mark = id => `TargetIcon 1B:10000001:Player:0000:0000:${id}:0000:0000:0000`
  partial(run.log(100.0, mark("0117")).alerts, [{"messageKey": "laserOnYou"}])
  equal(run.log(200.0, mark("0217")).alerts, [])
  run.log(300.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  partial(run.log(400.0, mark("0217")).alerts, [{"messageKey": "laserOnYou"}])
})
