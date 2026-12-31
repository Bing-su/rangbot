open EncounterTimelineScenario
let registration = registration("ew-raid-p8s")
let boss: Input.actor = {id: "40000001", name: "Hephaistos"}
let player: Input.actor = {id: "10000001", name: "Player One"}
let other: Input.actor = {id: "10000002", name: "Party Two"}
let enter = () => {
  let run = createDriver(registration, "p8s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "440", "elapsedMs": 0.0}))->ignore
  run.log(
    0.0,
    `02|2021-04-26T14:19:48.0400000-04:00|${Driver.text(player.id)}|${Driver.text(
        player.name,
      )}|00000000000000000000000000000000`,
  )->ignore
  run
}
let waveTarget = (abilityId, actionSequence, timestampMs, target: Input.actor, targetIndex) => {
  let fields =
    Input.action(
      abilityId,
      boss,
      Some({actionSequence, target, targetIndex, targetCount: 2.0}),
    )->String.split("|")
  fields->Array.setUnsafe(1, Date.toISOString(Date.fromTime(timestampMs)))
  fields->Array.join("|")
}
check("p8s", "starts the final phase autos reminder after the silently suppressed opening", () => {
  let run = enter()
  run.log(100.0, "260 104:0:0:1:1")->ignore
  run.log(200.0, "260 104:1:1:1:1")->ignore
  run.log(5200.0, Input.action("72C2", boss, None))->ignore
  run.log(11200.0, Input.cast("79DF", boss, None, None))->ignore
  equal(run.tick(14200.0).alerts, [])
  run.log(16200.0, Input.action("79DF", boss, None))->ignore
  equal(run.tick(24400.0).alerts, [])
  equal(run.tick(27500.0).alerts, [])
  equal(run.tick(83899.0).alerts, [])
  partial(run.tick(83900.0).alerts, [{"messageKey": "tankAutos", "dueMs": 83900.0}])
  equal(run.tick(87000.0).alerts, [])
})

check(
  "p8s",
  "combines the stored Sunforge idea once and suppresses the redundant Pinion cast",
  () => {
    let run = enter()
    partial(
      run.log(100.0, Input.cast("7914", boss, None, None)).alerts,
      [{"messageKey": "conceptual.spread", "severity": "info"}],
    )
    partial(
      run.log(300.0, Input.cast("7913", boss, None, None)).alerts,
      [{"messageKey": "move.in-spread"}],
    )
    equal(run.log(301.0, Input.cast("7913", {...boss, id: "40000002"}, None, None)).alerts, [])
    partial(
      run.log(302.0, Input.cast("7912", boss, None, None)).alerts,
      [{"messageKey": "move.out"}],
    )
  },
)

[true, false]->Array.forEach(first =>
  check(
    "p8s",
    `keeps the personal Uplift count on a 22 row, first row present=${Driver.text(first)}`,
    () => {
      let run = enter()
      let nonRecipient = first
        ? run.log(
            100.0,
            Input.action("7935", boss, Some({actionSequence: "8000D111", target: other})),
          ).alerts
        : []
      partial(
        nonRecipient,
        first ? [{"messageKey": "number", "durationMs": 1700.0, "values": {"num": 1.0}}] : [],
      )
      let personal = run.log(
        101.0,
        Input.action(
          "7935",
          boss,
          Some({actionSequence: "8000D111", target: player, targetIndex: 1.0, targetCount: 2.0}),
        ),
      ).alerts
      partial(
        personal->Array.at(-1),
        {"messageKey": "number", "durationMs": 13300.0, "values": {"num": 1.0}},
      )
      let following = run.log(
        2800.0,
        Input.action("7935", boss, Some({actionSequence: "8000D112", target: other})),
      ).alerts
      partial(following, [{"messageKey": "number", "durationMs": 1700.0, "values": {"num": 2.0}}])
    },
  )
)

check(
  "p8s",
  "keeps the Uplift number from the affected execution when its target rows interleave",
  () => {
    let run = enter()
    run.log(77200.0, waveTarget("7935", "A001", 77200.0, other, 0.0))->ignore
    partial(
      run.log(79300.0, waveTarget("7935", "A002", 79300.0, other, 0.0)).alerts,
      [{"messageKey": "number", "durationMs": 1700.0, "values": {"num": 2.0}}],
    )
    partial(
      run.log(79301.0, waveTarget("7935", "A001", 77200.0, player, 1.0)).alerts,
      [{"messageKey": "number", "durationMs": 13300.0, "values": {"num": 1.0}}],
    )
  },
)

check(
  "p8s",
  "assigns the tower for the player's own Fire III wave even after the next wave",
  () => {
    let run = enter()
    run.log(185000.0, Input.cast("75ED", boss, None, None))->ignore
    run.log(186500.0, waveTarget("75F0", "A001", 186500.0, other, 0.0))->ignore
    run.log(189500.0, waveTarget("75F0", "A002", 189500.0, other, 0.0))->ignore
    partial(
      run.log(189501.0, waveTarget("75F0", "A001", 186500.0, player, 1.0)).alerts,
      [{"messageKey": "number", "durationMs": 7900.0, "values": {"num": 1.0}}],
    )
    partial(
      run.log(197000.0, Input.cast("7A88", boss, None, None)).alerts,
      [{"messageKey": "soakTower", "values": {"num": 1.0}}],
    )
  },
)

check(
  "p8s",
  "excludes Deformation hits from the first-wave tower partners with padded roster IDs",
  () => {
    let run = enter()
    let party = Array.fromInitializer(~length=8, ordinal => {
      let index = Int.toFloat(ordinal)

      let number = index +. 1.0
      {
        "id": `001000000${Driver.text(number)}`,
        "name": `Player ${Driver.text(number)}`,
        "job": JobIds.jobIds.whm->Int.toFloat,
        "level": 90.0,
        "worldId": 0.0,
        "inParty": true,
        "contentId": 0.0,
        "flags": 1.0,
        "objectId": 268435456.0 +. number,
        "territoryType": 1088.0,
        "partyType": "Party",
      }
    })
    run.next(
      Driver.wire({
        "kind": "overlayEvent",
        "elapsedMs": 1.0,
        "payload": Driver.json({
          "type": "PartyChanged",
          "party": party,
          "partyInfo": {
            "allianceFlags": 0.0,
            "memberCount": party->Array.length,
            "partyId": 0.0,
            "partyId_2": 0.0,
            "partyLeaderIndex": 0.0,
            "currentPartyFlags": 0.0,
          },
        }),
      }),
    )->ignore
    run.log(100.0, Input.cast("79D9", boss, None, None))->ignore
    [2.0, 3.0, 4.0, 5.0]->Array.forEach(number => {
      run.log(
        200.0,
        Input.action(
          "79DB",
          boss,
          Some({
            target: {id: `1000000${Driver.text(number)}`, name: `Player ${Driver.text(number)}`},
          }),
        ),
      )->ignore
    })
    partial(
      run.tick(700.0).alerts,
      [
        {
          "messageKey": "tower.first-multiple",
          "values": {"player1": "Player 6", "player2": "Player 7", "player3": "Player 8"},
        },
      ],
    )
  },
)

check(
  "p8s",
  "collects snake assignments before calling the partner and switches to Snake 2 after the call",
  () => {
    let run = enter()
    run.log(1000.0, Input.gain("BBD", boss, other, None, None))->ignore
    run.log(1001.0, Input.gain("D17", boss, player, None, None))->ignore
    run.log(1002.0, Input.gain("BBD", boss, player, None, None))->ignore
    run.log(1003.0, Input.gain("D17", boss, other, None, None))->ignore
    equal(run.tick(1299.0).alerts, [])
    partial(
      run.tick(1300.0).alerts,
      [{"messageKey": "snake.2-gaze", "severity": "info", "values": {"player": other.name}}],
    )
    run.log(5000.0, Input.gain("D18", boss, other, None, None))->ignore
    run.log(5001.0, Input.gain("D17", boss, player, Some("00"), Some(23.0)))->ignore
    run.log(5002.0, Input.gain("D17", boss, other, Some("00"), Some(29.0)))->ignore
    run.log(5003.0, Input.gain("D18", boss, player, None, None))->ignore
    partial(
      run.tick(5300.0).alerts,
      [
        Replay.raw({"messageKey": "snake.early-gaze", "severity": "alert", "durationMs": 6000.0}),
        Replay.raw({
          "messageKey": "snake.shriek",
          "severity": "info",
          "values": {"player": other.name},
        }),
      ],
    )
  },
)

check(
  "p8s",
  "combines the first Alignment with Ashing Blaze, then reverses only the observed target",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("79DF", boss, None, None))->ignore
    partial(
      run.log(1000.0, Input.gain("9F8", boss, other, Some("1E0"), None)).alerts,
      [{"messageKey": "alignment.bait-stack", "severity": "alert"}],
    )
    equal(run.log(2000.0, Input.action("79BF", boss, None)).alerts, [])
    partial(
      run.log(2100.0, Input.cast("79D7", boss, None, None)).alerts,
      [{"messageKey": "alignment.right-spread", "severity": "alert"}],
    )
    run.log(13000.0, Input.gain("D15", boss, other, None, None))->ignore
    partial(
      run.log(14000.0, Input.gain("9F8", boss, other, Some("1DC"), None)).alerts,
      [{"messageKey": "alignment.first-ice", "severity": "alarm"}],
    )
  },
)

let channel = location => {
  `257|2021-04-26T14:19:48.0400000-04:00|800375AB|00020001|${location}|00|0000|00000000000000000000000000000000`
}
check(
  "p8s",
  "gates Arcane Channel to the final phase and uses the observed perfected partner",
  () => {
    let run = enter()
    run.log(100.0, channel("2E"))->ignore
    equal(run.tick(200.0).alerts, [])
    run.log(1000.0, Input.cast("79DF", boss, None, None))->ignore
    run.log(2000.0, Input.cast("79AC", boss, None, None))->ignore
    run.log(2100.0, Input.gain("D02", boss, player, Some("00"), Some(26.0)))->ignore
    run.log(2101.0, Input.gain("D12", boss, player, None, None))->ignore
    partial(
      run.tick(2600.0).alerts,
      [{"messageKey": "conceptSplice", "values": {"concept": "long-alpha", "splice": "multi"}}],
    )
    run.log(4000.0, Input.gain("D05", boss, player, None, None))->ignore
    run.log(4001.0, Input.gain("D06", boss, other, None, None))->ignore
    run.log(5000.0, channel("2E"))->ignore
    partial(
      run.tick(5100.0).alerts,
      [{"messageKey": "colorTowerPlayer", "values": {"color": "green", "player": other.name}}],
    )
  },
)

[true, false]->Array.forEach(complete =>
  check(
    "p8s",
    `waits for fresh Suneater positions before naming the safe side, complete=${Driver.text(
        complete,
      )}`,
    () => {
      let run = enter()
      let first: Input.actor = {id: "40000010", name: "Suneater"}
      let second: Input.actor = {id: "40000011", name: "Suneater"}
      run.log(1000.0, Input.cast("7925", first, None, None))->ignore
      run.log(1001.0, Input.cast("7925", second, None, None))->ignore
      equal(run.tick(1500.0).alerts, [])
      let request = run.request(Some(run.tick(1501.0)))
      partial(request, {"actorIds": [first.id, second.id], "notBeforeMs": 1501.0})
      let positions: array<PositionQueryFields.sample> = [
        {actorId: first.id, x: 110.0, y: 90.0, sampledAtMs: 1501.0},
        {actorId: second.id, x: 90.0, y: 90.0, sampledAtMs: 1501.0},
      ]
      partial(
        run.reply(
          1502.0,
          request,
          PositionQuery.Positions({
            positions: complete ? positions : positions->Array.slice(~start=0, ~end=1),
          }),
        ).alerts,
        complete ? [{"messageKey": "ventSafe", "values": {"dir": "S"}}] : [],
      )
    },
  )
)

let targetX = LogLineDefinitions.fieldIndex("21", "targetX")
let targetY = LogLineDefinitions.fieldIndex("21", "targetY")
let footfallsJump = (id, x, y) => {
  let fields = Input.action(id, boss, None)->String.split("|")
  fields->Array.setUnsafe(targetX, Driver.text(x))
  fields->Array.setUnsafe(targetY, Driver.text(y))
  fields->Array.join("|")
}
check(
  "p8s",
  "preserves Footfalls reminder timing and gives the observed knockback direction without torch data",
  () => {
    let run = enter()
    run.log(1000.0, Input.cast("7917", boss, None, None))->ignore
    partial(
      run.log(2000.0, footfallsJump("793D", 100.0, 90.0)).alerts,
      [{"messageKey": "footfalls.first", "values": {"dir": "S", "concept": "healerGroups"}}],
    )
    run.log(3000.0, footfallsJump("793C", 100.0, 110.0))->ignore
    run.log(5000.0, Input.cast("793E", boss, None, Some({castTimeSeconds: 3.9})))->ignore
    equal(run.tick(8899.0).alerts, [])
    partial(
      run.tick(8900.0).alerts,
      [{"messageKey": "footfalls.wait", "durationMs": 4000.0, "values": {"dir": "S"}}],
    )
    run.log(15000.0, Input.cast("793E", boss, None, Some({castTimeSeconds: 3.9})))->ignore
    partial(
      run.tick(18900.0).alerts,
      [
        {
          "messageKey": "footfalls.knockback",
          "severity": "alert",
          "durationMs": 4000.0,
          "values": {"dir": "S"},
        },
      ],
    )
  },
)

check("p8s", "a repeated Uplift target stays silent beyond the next wave", () => {
  let run = enter()
  let first = waveTarget("7935", "A001", 100.0, player, 1.0)
  run.log(100.0, first)->ignore
  run.log(2200.0, waveTarget("7935", "A002", 2200.0, other, 0.0))->ignore
  equal(run.log(2300.0, first).alerts, [])
})

check("p8s", "a stale Fire III target cannot suppress a new tower assignment after reset", () => {
  let run = enter()
  run.log(100.0, Input.cast("75ED", boss, None, None))->ignore
  run.log(200.0, waveTarget("75F0", "A001", 200.0, other, 0.0))->ignore
  run.log(30000.0, Input.cast("75ED", boss, None, None))->ignore
  run.log(31000.0, waveTarget("75F0", "A002", 31000.0, other, 0.0))->ignore
  equal(run.log(31001.0, waveTarget("75F0", "A001", 200.0, player, 1.0)).alerts, [])
  partial(
    run.log(31002.0, waveTarget("75F0", "A002", 31000.0, player, 1.0)).alerts,
    [{"messageKey": "number", "durationMs": 7900.0, "values": {"num": 1.0}}],
  )
  partial(
    run.log(38000.0, Input.cast("7A88", boss, None, None)).alerts,
    [{"messageKey": "soakTower", "values": {"num": 1.0}}],
  )
})

check("p8s", "a repeated second-wave hit still assigns only the second tower", () => {
  let run = enter()
  run.log(100.0, Input.cast("75ED", boss, None, None))->ignore
  run.log(200.0, waveTarget("75F0", "A001", 200.0, other, 0.0))->ignore
  run.log(3200.0, waveTarget("75F0", "A002", 3200.0, other, 0.0))->ignore
  let hit = waveTarget("75F0", "A002", 3200.0, player, 1.0)
  partial(run.log(3201.0, hit).alerts, [{"messageKey": "number", "values": {"num": 2.0}}])
  equal(run.log(3202.0, hit).alerts, [])
  equal(run.log(8000.0, Input.cast("7A88", boss, None, None)).alerts, [])
  partial(
    run.log(11000.0, Input.cast("7A88", boss, None, None)).alerts,
    [{"messageKey": "soakTower", "values": {"num": 2.0}}],
  )
})

check("p8s", "requires complete Flare targets before advising the player to enter Protean", () => {
  let run = enter()
  let missed = waveTarget("72CE", "FA1", 100.0, other, 0.0)
  run.log(100.0, missed)->ignore
  equal(run.tick(600.0).alerts, [])
  equal(run.log(1300.0, waveTarget("72CE", "FA1", 100.0, player, 1.0)).alerts, [])
  equal(run.tick(1800.0).alerts, [])
  run.log(3000.0, Input.action("72CE", boss, Some({target: other})))->ignore
  partial(run.tick(3500.0).alerts, [{"messageKey": "flareInProtean"}])
})

check(
  "p8s",
  "a personal Flare is immediate even on a partial packet and belongs to one wave",
  () => {
    let run = enter()
    let hit = waveTarget("72CE", "FB1", 100.0, player, 1.0)
    partial(run.log(100.0, hit).alerts, [{"messageKey": "flareAvoidProtean"}])
    equal(run.log(120.0, hit).alerts, [])
    equal(run.tick(600.0).alerts, [])
    run.log(3000.0, Input.action("72CE", boss, Some({target: other})))->ignore
    equal(run.log(3010.0, hit).alerts, [])
    partial(run.tick(3500.0).alerts, [{"messageKey": "flareInProtean"}])
  },
)

check("p8s", "Flare decides once for all executions and resolves late player identity", () => {
  let run = createDriver(registration, "p8s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "440", "elapsedMs": 0.0}))->ignore
  run.log(100.0, Input.action("72CE", boss, Some({target: other})))->ignore
  run.log(150.0, Input.action("72CE", boss, Some({target: player})))->ignore
  run.log(200.0, "ChangePrimaryPlayer 02:10000001:Player One")->ignore
  partial(run.tick(600.0).alerts, [{"messageKey": "flareAvoidProtean"}])
  equal(run.tick(650.0).alerts, [])
})

check("p8s", "the last personal claim supersedes an earlier hit on a different wave", () => {
  let run = enter()
  run.log(100.0, Input.cast("75ED", boss, None, None))->ignore
  run.log(200.0, waveTarget("75F0", "A001", 200.0, player, 0.0))->ignore
  run.log(3200.0, waveTarget("75F0", "A002", 3200.0, player, 0.0))->ignore
  equal(run.log(8000.0, Input.cast("7A88", boss, None, None)).alerts, [])
  partial(
    run.log(11000.0, Input.cast("7A88", boss, None, None)).alerts,
    [{"messageKey": "soakTower", "values": {"num": 2.0}}],
  )
})
