open EncounterTimelineScenario
let registration = registration("ew-raid-p4s")
let boss: Input.actor = {id: "40000001", name: "Hesperos"}
let player: Input.actor = {id: "10000001", name: "Player"}
let partner: Input.actor = {id: "10000002", name: "Partner"}
let enter = () => {
  let run = createDriver(registration, "p4s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3F1", "elapsedMs": 0.0}))->ignore
  run.log(
    1.0,
    `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
  )->ignore
  run
}
[
  {
    "firstEffectAt": 23200.0,
    "firstTarget": player,
    "firstAlerts": [{"messageKey": "roleTethers", "values": {"role": "dps"}}],
    "lateAlerts": [],
  },
  {
    "firstEffectAt": 23200.0,
    "firstTarget": ({id: "10000003", name: "Unknown"}: Input.actor),
    "firstAlerts": [],
    "lateAlerts": [{"messageKey": "roleTethers", "values": {"role": "dps"}}],
  },
  {
    "firstEffectAt": 33501.0,
    "firstTarget": player,
    "firstAlerts": [{"messageKey": "roleTethers", "values": {"role": "dps"}}],
    "lateAlerts": [],
  },
]->Array.forEach(scenario =>
  check(
    "p4s",
    `keeps Bloodrake rounds separate at ${Driver.text(
        scenario["firstEffectAt"],
      )} for ${scenario["firstTarget"].name}`,
    () => {
      let run = enter()
      run.next(
        Driver.wire({
          "kind": "playerSnapshot",
          "playerId": player.id,
          "job": JobIds.jobIds.pld->Int.toFloat,
          "elapsedMs": 2.0,
        }),
      )->ignore
      let partnerJob = hex(JobIds.jobIds.drg->Int.toFloat)->String.padStart(2, "0")
      run.log(
        3.0,
        `AddCombatant 03:${Driver.text(partner.id)}:${Driver.text(partner.name)}:${Driver.text(
            partnerJob,
          )}:5A:0000:00::0:0:100:100:0:0:0:0:100:100:0:0`,
      )->ignore
      let cast = Input.cast("69D8", boss, None, Some({castTimeSeconds: 5.0}))
      run.log(18200.0, cast)->ignore
      let secondCastAt = 33500.0
      if scenario["firstEffectAt"] > secondCastAt {
        run.log(secondCastAt, cast)->ignore
      }
      let first: Input.aim = {
        actionSequence: "1A",
        targetIndex: 1.0,
        targetCount: 4.0,
        target: scenario["firstTarget"],
      }
      partial(
        run.log(scenario["firstEffectAt"], Input.action("69D8", boss, Some(first))).alerts,
        scenario["firstAlerts"],
      )
      if scenario["firstEffectAt"] < secondCastAt {
        run.log(secondCastAt, cast)->ignore
      }
      partial(
        run.log(
          38500.0,
          Input.action(
            "69D8",
            boss,
            Some({actionSequence: "1B", targetIndex: 1.0, targetCount: 4.0, target: partner}),
          ),
        ).alerts,
        [{"messageKey": "roleDebuffs", "values": {"role": "supports"}}],
      )
      partial(
        run.log(
          38501.0,
          Input.action(
            "69D8",
            boss,
            Some({...first, actionSequence: "001a", targetIndex: 2.0, target: player}),
          ),
        ).alerts,
        scenario["lateAlerts"],
      )
      equal(run.log(38502.0, Input.gain("AF2", boss, player, Some("00"), Some(10.0))).alerts, [])
    },
  )
)

[
  ("69FD", "northCape"),
  ("69FF", "eastCape"),
  ("69FE", "southCape"),
  ("6A00", "westCape"),
]->Array.forEach(((abilityId, messageKey)) =>
  check("p4s", `announces Cape ${abilityId} as Info and its knockback as Alert`, () => {
    let run = enter()
    let cast = Input.cast(abilityId, boss, None, Some({castTimeSeconds: 7.0}))
    partial(run.log(129000.0, cast).alerts, [{"messageKey": messageKey, "severity": "info"}])
    equal(run.tick(130999.0).alerts, [])
    partial(run.tick(131000.0).alerts, [{"messageKey": "global.knockback", "severity": "alert"}])
  })
)

check(
  "p4s",
  "keeps both Well Pinax schedules, even when the second cape consumes their shared flag",
  () => {
    let run = enter()
    let cast = () => Input.cast("69D6", boss, None, Some({castTimeSeconds: 8.0}))
    partial(run.log(110000.0, cast()).alerts, [{"messageKey": "well", "severity": "info"}])
    equal(run.tick(112999.0).alerts, [])
    partial(
      run.tick(113000.0).alerts,
      [{"messageKey": "middleKnockback", "severity": "info", "durationMs": 5000.0}],
    )
    partial(run.log(120000.0, cast()).alerts, [{"messageKey": "wellShift", "severity": "info"}])
    run.log(122000.0, Input.cast("69FD", boss, None, Some({castTimeSeconds: 8.0})))->ignore
    equal(run.tick(125599.0).alerts, [])
    partial(
      run.tick(125600.0).alerts,
      [{"messageKey": "global.knockback", "severity": "alert", "durationMs": 2400.0}],
    )
  },
)

check("p4s", "reminds the local Curtain Call group two after the second break duration", () => {
  let run = enter()
  run.log(430000.0, Input.cast("6A36", boss, None, None))->ignore
  partial(
    run.log(431000.0, Input.gain("AF4", boss, player, Some("00"), Some(22.0))).alerts,
    [{"messageKey": "curtainGroup", "severity": "info", "values": {"num": 2.0}}],
  )
  run.log(435000.0, Input.gain("B7D", boss, partner, Some("00"), Some(4.0)))->ignore
  equal(run.tick(439000.0).alerts, [])
  run.log(440000.0, Input.gain("B7D", boss, partner, Some("00"), Some(4.0)))->ignore
  equal(run.tick(443999.0).alerts, [])
  partial(
    run.tick(444000.0).alerts,
    [{"messageKey": "curtainGroup", "severity": "info", "values": {"num": 2.0}}],
  )
})

check("p4s", "does not reuse a prior act's tether color", () => {
  let run = enter()
  run.log(100.0, Input.cast("6EB4", boss, None, None))->ignore
  run.log(
    101.0,
    `TargetIcon 1B:${Driver.text(player.id)}:${Driver.text(
        player.name,
      )}:0000:0000:012F:0000:0000:0000`,
  )->ignore
  let tether = (~from=partner, ()) =>
    `Tether 23:${Driver.text(from.id)}:${Driver.text(from.name)}:${Driver.text(
        player.id,
      )}:${Driver.text(player.name)}:0000:0000:00AC:0:0:0`
  partial(
    run.log(102.0, tether()).alerts,
    [{"messageKey": "orangePartner", "values": {"player": partner.name}}],
  )
  run.log(200.0, Input.cast("6EB6", boss, None, None))->ignore
  equal(run.log(210.0, tether(~from=boss, ())).alerts, [])
  equal(run.tick(1500.0).alerts, [])
})

check("p4s", "numbers Fleeting Impulse by execution even when a personal hit arrives late", () => {
  let run = enter()
  let hit = (actionSequence, target, targetIndex) =>
    Input.action("6A1C", boss, Some({actionSequence, target, targetIndex, targetCount: 2.0}))
  run.log(100.0, hit("A001", partner, 0.0))->ignore
  run.log(1500.0, hit("A002", partner, 0.0))->ignore
  partial(
    run.log(1501.0, hit("A001", player, 1.0)).alerts,
    [{"messageKey": "impulse", "values": {"num": 1.0}}],
  )
  equal(run.log(3000.0, hit("A001", player, 1.0)).alerts, [])
  partial(
    run.log(3100.0, hit("A003", player, 0.0)).alerts,
    [{"messageKey": "impulse", "values": {"num": 3.0}}],
  )
})

check("p4s", "an act change closes the previous Impulse sequence", () => {
  let run = enter()
  run.log(100.0, Input.action("6A1C", boss, Some({actionSequence: "B1", target: partner})))->ignore
  run.log(200.0, Input.cast("6EB7", boss, None, None))->ignore
  equal(
    run.log(300.0, Input.action("6A1C", boss, Some({actionSequence: "B1", target: player}))).alerts,
    [],
  )
  partial(
    run.log(400.0, Input.action("6A1C", boss, Some({actionSequence: "B2", target: player}))).alerts,
    [{"messageKey": "impulse", "values": {"num": 1.0}}],
  )
})

[("40000010", "baitJumpW", "baitJumpE"), ("40000017", "baitJumpE", "baitJumpW")]->Array.forEach(((
  thorn,
  first,
  second,
)) =>
  check("p4s", `reads thorn ${thorn} for both Kothornos previews`, () => {
    let run = enter()
    for index in 0 to 7 {
      let id = "4000001" ++ Int.toString(index)
      run.log(
        10.0 +. Int.toFloat(index),
        `AddCombatant 03:${id}:Hesperos:00:5A:0000:00::123:456:100:100:0:0:0:0:100:100:0:0`,
      )->ignore
    }
    run.log(26200.0, Input.cast("6A0C", boss, None, None))->ignore
    run.log(137900.0, Input.cast("6EB5", boss, None, None))->ignore
    run.log(150000.0, `Tether 23:${thorn}:Hesperos:10000001:Player:0000:0000:00AD:0:0:0`)->ignore
    run.tick(157999.0)->ignore
    partial(run.tick(158000.0).alerts, [{"messageKey": first}])
    run.tick(168199.0)->ignore
    partial(run.tick(168200.0).alerts, [{"messageKey": second}])
  })
)
