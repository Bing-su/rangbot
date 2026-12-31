open EncounterTimelineScenario
let registration = registration("ew-raid-p6s")
let boss: Input.actor = {id: "40000001", name: "Hegemone"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let enter = () => {
  let run = createDriver(registration, "p6s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43C", "elapsedMs": 0.0}))->ignore
  run.log(
    1.0,
    `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
  )->ignore
  run
}
let mapEffect = (location, flags) => {
  `257|2023-05-01T12:00:00.000Z|800375A9|${flags}|${location}|F3|0000|dd76513d3dd59f5a`
}
["7869", "788B"]->Array.forEach(id =>
  check("p6s", `tells players to move away after ${id} resolves`, () => {
    let run = enter()
    partial(
      run.log(100.0, Input.action(id, boss, None)).alerts,
      [{"messageKey": "global.moveAway", "severity": "info"}],
    )
  })
)

check(
  "p6s",
  "waits two seconds for the first Polyominoid flags and counts the mixed Ability rows once",
  () => {
    let run = enter()
    let actionSequence = "00007001"
    run.log(42000.0, Input.action("7866", boss, Some({actionSequence: actionSequence})))->ignore
    run.log(
      42001.0,
      Input.action("7866", boss, Some({actionSequence, targetIndex: 1.0, targetCount: 2.0})),
    )->ignore
    run.log(43830.0, mapEffect("0C", "00020001"))->ignore
    run.log(43831.0, mapEffect("05", "00400020"))->ignore
    equal(run.tick(43999.0).alerts, [])
    partial(
      run.tick(44000.0).alerts,
      [
        {
          "messageKey": "polyPair",
          "severity": "info",
          "durationMs": 10000.0,
          "values": {"dir1": "insideEast", "dir2": "outsideWest"},
        },
      ],
    )
  },
)

check(
  "p6s",
  "includes a side effect delivered after Aetheronecrosis but before its reminder",
  () => {
    let run = enter()
    run.log(324000.0, Input.gain("CF9", boss, player, Some("00"), Some(12.0)))->ignore
    run.log(324030.0, Input.gain("CF7", boss, player, Some("00"), Some(30.0)))->ignore
    equal(run.tick(324099.0).alerts, [])
    partial(
      run.tick(324100.0).alerts,
      [
        {
          "messageKey": "baitOrder",
          "severity": "info",
          "durationMs": 24300.0,
          "values": {"side": "left", "num": 3.0},
        },
      ],
    )
  },
)

check("p6s", "counts Predation hits across interleaved rows after the suppression interval", () => {
  let run = enter()
  run.log(324000.0, Input.gain("CF9", boss, player, Some("00"), Some(16.0)))->ignore
  run.log(335800.0, Input.action("787A", boss, Some({actionSequence: "1A"})))->ignore
  run.log(339900.0, Input.action("787B", boss, Some({actionSequence: "1B"})))->ignore
  equal(
    run.log(
      341000.0,
      Input.action(
        "787A",
        boss,
        Some({actionSequence: "001a", targetIndex: 1.0, targetCount: 8.0}),
      ),
    ).alerts,
    [],
  )
  partial(
    run.log(343900.0, Input.action("787A", boss, None)).alerts,
    [{"messageKey": "inBait.4", "dueMs": 343900.0}],
  )
})

check("p6s", "checks every Dark Sphere recipient and discards the completed group", () => {
  let run = enter()
  run.log(530000.0, Input.cast("7880", boss, Some(other), None))->ignore
  run.log(530100.0, Input.cast("7880", boss, Some(player), None))->ignore
  equal(run.tick(530499.0).alerts, [])
  partial(run.tick(530500.0).alerts, [{"messageKey": "global.spread"}])
  run.log(533000.0, Input.cast("7880", boss, Some(other), None))->ignore
  partial(run.tick(533500.0).alerts, [{"messageKey": "global.stackMarker"}])
})

let replayThroughCachexiaOne = (run: Driver.driver) => {
  [(42000.0, "7866"), (185700.0, "7868"), (268700.0, "7868")]->Array.forEach(((at, abilityId)) => {
    run.log(at, Input.action(abilityId, boss, None))->ignore
    run.tick(at +. 2000.0)->ignore
  })
  run.log(317600.0, Input.action("7876", boss, Some({actionSequence: "1C"})))->ignore
  run.log(324000.0, Input.gain("CF7", boss, player, Some("00"), Some(30.0)))->ignore
  run.log(395000.0, Input.action("7866", boss, None))->ignore
  run.tick(397000.0)->ignore
  run.log(456600.0, Input.action("7868", boss, Some({actionSequence: "1A"})))->ignore
  run.tick(458600.0)->ignore
}
[(false, "none"), (true, "none"), (false, "cachexia"), (false, "polyominoid")]->Array.forEach(((
  omitted,
  late,
)) =>
  check(
    "p6s",
    `uses only the current Cachexia side, missing second debuff=${Driver.text(
        omitted,
      )}, late action=${Driver.text(late)}`,
    () => {
      let run = enter()
      replayThroughCachexiaOne(run)->ignore
      run.log(509700.0, Input.action("7876", boss, None))->ignore
      if !omitted {
        run.log(516000.0, Input.gain("CF8", boss, player, Some("00"), Some(30.0)))->ignore
      }
      if late == "cachexia" {
        run.log(
          516001.0,
          Input.action(
            "7876",
            boss,
            Some({actionSequence: "001c", targetIndex: 1.0, targetCount: 8.0}),
          ),
        )->ignore
      }
      run.log(531800.0, Input.action("7868", boss, Some({actionSequence: "1B"})))->ignore
      if late == "polyominoid" {
        run.log(
          531801.0,
          Input.action(
            "7868",
            boss,
            Some({actionSequence: "001a", targetIndex: 1.0, targetCount: 8.0}),
          ),
        )->ignore
      }
      run.log(533630.0, mapEffect("01", "00400020"))->ignore
      run.log(533631.0, mapEffect("0F", "00020001"))->ignore
      run.log(533632.0, mapEffect("08", "00020001"))->ignore
      run.log(533633.0, "Tether 23:40000051:Tile:40000052:Tile:0000:0000:00CF:0:0:0")->ignore
      let request = run.request(Some(run.tick(533800.0)))
      let tiles = run.reply(
        533820.0,
        request,
        PositionQuery.Positions({
          positions: [
            {actorId: "40000051", x: 85.0, y: 85.0, sampledAtMs: 533810.0},
            {actorId: "40000052", x: 85.0, y: 95.0, sampledAtMs: 533810.0},
          ],
        }),
      )
      partial(
        tiles.alerts,
        omitted
          ? []
          : [
              {
                "messageKey": "polySix",
                "values": {"side": "right", "dir1": "cornerSE", "dir2": "outsideENE"},
              },
            ],
      )
      run.log(540000.0, Input.cast("7880", boss, Some(player), None))->ignore
      partial(
        run.tick(540500.0).alerts,
        [
          omitted
            ? Replay.raw({"messageKey": "global.spread"})
            : Replay.raw({"messageKey": "sphereSpread", "values": {"side": "right"}}),
        ],
      )
    },
  )
)

check("p6s", "discards late Dark Sphere targets during the completed group's cooldown", () => {
  let run = enter()
  run.log(1000.0, Input.cast("7880", boss, Some(player), None))->ignore
  partial(run.tick(1500.0).alerts, [{"messageKey": "global.spread"}])
  equal(run.log(1700.0, Input.cast("7880", boss, Some(player), None)).alerts, [])
  run.log(4000.0, Input.cast("7880", boss, Some(other), None))->ignore
  partial(run.tick(4500.0).alerts, [{"messageKey": "global.stackMarker"}])
})

check("p6s", "a new Cachexia cancels the previous predation reminder", () => {
  let run = enter()
  run.log(100.0, Input.gain("CF9", boss, player, Some("00"), Some(20.0)))->ignore
  run.log(200.0, Input.cast("7878", boss, None, Some({castTimeSeconds: 8.0})))->ignore
  run.log(300.0, Input.action("7876", boss, None))->ignore
  equal(run.tick(4200.0).alerts, [])
})

check("p6s", "does not pair a pending bait with a side from a new Cachexia", () => {
  let run = enter()
  run.log(100.0, Input.gain("CF9", boss, player, Some("00"), Some(12.0)))->ignore
  run.log(120.0, Input.action("7876", boss, None))->ignore
  run.log(150.0, Input.gain("CF7", boss, player, Some("00"), Some(30.0)))->ignore
  equal(run.tick(200.0).alerts, [])
  run.log(250.0, Input.gain("CF9", boss, player, Some("00"), Some(16.0)))->ignore
  partial(run.tick(350.0).alerts, [{"messageKey": "baitOrder", "values": {"num": 4.0}}])
})

check("p6s", "resolves the Dark Sphere player at delivery when identity arrives late", () => {
  let run = createDriver(registration, "p6s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43C", "elapsedMs": 0.0}))->ignore
  run.log(100.0, Input.cast("7880", boss, Some(player), None))->ignore
  run.log(200.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  partial(run.tick(600.0).alerts, [{"messageKey": "global.spread"}])
})

check("p6s", "keeps only the latest Transmission direction and skips a cleansed cleave", () => {
  let run = enter()
  let front = Input.gain("D48", boss, player, Some("00"), Some(10.0))
  let rear = Input.gain("CF3", boss, player, Some("00"), Some(10.0))
  partial(run.log(1000.0, front).alerts, [{"messageKey": "laterFront"}])
  partial(run.log(2000.0, rear).alerts, [{"messageKey": "laterRear"}])
  equal(run.tick(8000.0).alerts, [])
  partial(run.tick(9000.0).alerts, [{"messageKey": "rearCleave"}])
  run.log(15000.0, front)->ignore
  run.log(
    16000.0,
    "StatusRemove 1E:D48:Effect:0.00:40000001:Hegemone:10000001:Player:00:50000:50000",
  )->ignore
  equal(run.tick(22000.0).alerts, [])
})

check("p6s", "an unidentified Dark Sphere target does not imply a stack", () => {
  let run = enter()
  run.log(100.0, Input.cast("7880", boss, None, None))->ignore
  equal(run.tick(600.0).alerts, [])
  run.log(2000.0, Input.cast("7880", boss, None, None))->ignore
  run.log(2100.0, Input.cast("7880", boss, Some(player), None))->ignore
  partial(run.tick(2500.0).alerts, [{"messageKey": "global.spread"}])
})

check("p6s", "does not call a stack without a local player at the deadline", () => {
  let run = createDriver(registration, "p6s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43C", "elapsedMs": 0.0}))->ignore
  run.log(100.0, Input.cast("7880", boss, Some(other), None))->ignore
  equal(run.tick(600.0).alerts, [])
})

check("p6s", "counts Pathogenic Cells once even when a victim arrives after suppression", () => {
  let run = enter()
  let (first, second) = Input.twoTargetRows("7865", boss, "89")
  partial(run.log(100.0, second).alerts, [{"messageKey": "cellCounter", "values": {"num": 1.0}}])
  equal(run.log(1200.0, first).alerts, [])
  partial(
    run.log(1800.0, Input.action("7865", boss, None)).alerts,
    [{"messageKey": "cellCounter", "values": {"num": 2.0}}],
  )
})

[true, false]->Array.forEach(unknownFirst =>
  check(
    "p6s",
    `Dark Sphere uses the identified player when the untargeted row comes first=${Driver.text(
        unknownFirst,
      )}`,
    () => {
      let run = enter()
      let wave = (ms, known) => {
        let targets = unknownFirst ? [None, Some(known)] : [Some(known), None]
        targets->Array.forEachWithIndex(
          (target, i) =>
            run.log(ms +. Int.toFloat(i), Input.cast("7880", boss, target, None))->ignore,
        )
        run.tick(ms +. 500.0)
      }
      partial(wave(100.0, player).alerts, [{"messageKey": "global.spread"}])
      partial(wave(2100.0, other).alerts, [{"messageKey": "global.stackMarker"}])
      equal(run.failures, [])
    },
  )
)
