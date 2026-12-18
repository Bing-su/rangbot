open OrthosFixture

let enter = (~job=Jobs.jobIds.war, ()) => enterFloor("71-80", "en", ~job, ())
let kaliya = boss("Proto-Kaliya")
let drone = actor("4000000A", "Weapons Drone")
let decoy = {...drone, id: "4000000B"}
let charge = (id, target) => Input.gain(id, kaliya, target, Some("00"), Some(10.0))
let tether = (source: Input.actor, target: Input.actor) =>
  `Tether 23:${source.id}:${source.name}:${target.id}:${target.name}:0000:0000:0026:0:0:0`

let chargePair = (run: Driver.driver, atMs, ~playerEffect="D5A", ~droneEffect="D58", ()) => {
  run.log(atMs, charge(playerEffect, player))->ignore
  run.log(atMs +. 100.0, charge(droneEffect, drone))->ignore
  run.log(atMs +. 200.0, tether({...drone, id: "4000000a"}, player))->ignore
}

external substitutions: option<RuleTask.values> => option<ContentRuntime.values> = "%identity"

let rendered = async (run: Driver.driver) => {
  let catalogs = registration(prefix ++ "-71-80").catalogs
  let translator = await ContentRuntime.createI18n("en", catalogs)
  run.alerts->Array.map(alert => {
    ["en", "ko"]->Array.map(language => {
      let values = substitutions(alert.values)
      switch ContentRuntime.translate(translator, alert.messageKey, Some({language, ?values})) {
      | Translated({text}) => text
      | _ => JsError.throwWithMessage(`Missing ${language} translation for ${alert.messageKey}`)
      }
    })
  })
}

let options: Vitest.options = {timeout: 5000}

[
  ("7F7B", "Orthos Toco Toco", "global.awayFromFront"),
  ("81A8", "Orthos Primelephas", "global.outOfMelee"),
  ("81A6", "Orthos Coeurl", "global.getBehind"),
  ("7F90", "Orthos Thunderbeast", "global.getOut"),
  ("7F94", "Orthos Thunderbeast", "global.getIn"),
  ("7F7D", "Orthos Skatene", "global.outOfMelee"),
  ("81AF", "Orthos Flamebeast", "global.getBehind"),
  ("7F9B", "Bird of Orthos", "global.lookAway"),
  ("7ABF", kaliya.name, "global.getBehind"),
  ("7AC0", kaliya.name, "global.goRight"),
  ("7AC1", kaliya.name, "global.goLeft"),
]->Array.forEach(((ability, name, messageKey)) => {
  Vitest.verify(`matches cast ${ability} by ${name} regardless of preceding events`, () => {
    let run = enter()
    run.log(100.0, cast(ability, boss("Other caster")))->empty
    matches(run.log(200.0, cast(ability, boss(name))).alerts, [alarm(messageKey, 200)])
  })
})

asyncTest(
  "retains Gulo Gulo's extended warning and Coeurl's two escape sides",
  options,
  async () => {
    let run = enter()
    run.log(100.0, cast("81A9", boss("Orthos Gulo Gulo")))->ignore
    run.log(200.0, cast("7F87", actor(drone.id, "Orthos Coeurl")))->ignore
    matches(
      run.alerts,
      [
        raw({"severity": "alert", "dueMs": 100, "durationMs": 5000}),
        raw({"severity": "alert", "dueMs": 200}),
      ],
    )
    equal(
      await rendered(run),
      [
        ["Get Behind (Stay Behind)", "뒤로 이동 (뒤에 머물기)"],
        ["Go Front / Sides", "앞/옆으로"],
      ],
    )
  },
)

[
  (
    Jobs.jobIds.war,
    [
      "Stun or Break line-of-sight to Orthos Kargas",
      "기절 또는 Orthos Kargas의 시야 밖으로 숨기",
    ],
  ),
  (
    Jobs.jobIds.whm,
    ["Break line-of-sight to Orthos Kargas", "Orthos Kargas의 시야 밖으로 숨기"],
  ),
]->Array.forEach(((job, kargasText)) => {
  asyncTest(
    "uses the player's stun capability (" ++ Int.toString(job) ++ ") and warns at Ripe Banana",
    options,
    async () => {
      let run = enter(~job, ())
      run.log(100.0, cast("81AA", boss("Orthos Kargas")))->ignore
      run.log(200.0, cast("81AB", actor(drone.id, "Orthos Sasquatch")))->ignore
      matches(
        run.alerts,
        [{"severity": "alert", "dueMs": 100}, {"severity": "alert", "dueMs": 200}],
      )
      equal(
        await rendered(run),
        [
          kargasText,
          [
            "Break line-of-sight to Orthos Sasquatch",
            "Orthos Sasquatch의 시야 밖으로 숨기",
          ],
        ],
      )
    },
  )
})

asyncTest(
  "calls Revelation for the identified local or other target and keeps unknown targets neutral",
  options,
  async () => {
    let run = enter()
    let bird = boss("Bird of Orthos")
    run.log(100.0, castOn("7F9A", bird, player))->ignore
    run.log(200.0, castOn("7F9A", bird, other))->ignore
    run.log(300.0, cast("7F9A", bird))->ignore
    matches(
      run.alerts,
      [
        {"severity": "alert", "dueMs": 100},
        {"severity": "alert", "dueMs": 200},
        {"severity": "alert", "dueMs": 300},
      ],
    )
    let translated = await rendered(run)
    equal(translated[0], ["Away from Group", "다른 사람들과 떨어지기"])
    equal(translated[1], ["Away from Other", "\"Other\"에게서 멀어지기"])
    let neutral = (translated[2]->Option.getOrThrow)[0]->Option.getOrThrow
    equal(RegExp.test(/Group|Other|Player/, neutral), false)
  },
)

[
  (Jobs.jobIds.war, player, "global.tankCleaveOnYou"),
  (Jobs.jobIds.war, other, "global.tankCleave"),
  (Jobs.jobIds.blu, other, "global.tankCleave"),
  (Jobs.jobIds.whm, other, "global.avoidTankCleave"),
]->Array.forEach(((job, target, messageKey)) => {
  Vitest.verify("uses Resonance's info response for job " ++ Int.toString(job), () => {
    let run = enter(~job, ())
    matches(
      run.log(100.0, castOn("7ABE", kaliya, target)).alerts,
      [{"messageKey": messageKey, "severity": "info", "dueMs": 100}],
    )
  })
})

asyncTest(
  "calls the live push and pull directions from the local tether's exact drone",
  options,
  async () => {
    let run = enter()
    run.log(100.0, charge("D59", decoy))->ignore
    chargePair(run, 200.0, ~playerEffect="D5B", ~droneEffect="D59", ())
    run.log(500.0, cast("7AC2", kaliya))->ignore
    run.log(600.0, cast("7AC5", kaliya))->ignore
    chargePair(run, 700.0, ~droneEffect="D59", ())
    run.log(1000.0, cast("7AC2", kaliya))->ignore
    matches(run.alerts, [{"severity": "alert", "dueMs": 500}, {"severity": "alert", "dueMs": 1000}])
    equal(
      await rendered(run),
      [
        ["Get pushed into safe spot", "안전지대로 밀려나기"],
        ["Get pulled into safe spot", "안전지대로 당겨지기"],
      ],
    )
  },
)

[
  ("my charge", other, drone, player),
  ("linked drone charge", player, decoy, player),
  ("local tether", player, drone, other),
  ("both charges", other, decoy, player),
]->Array.forEach(((omitted, playerCharge, droneCharge, linkTarget)) => {
  Vitest.verify(`withholds the Ring direction when ${omitted} is absent`, () => {
    let run = enter()
    run.log(100.0, charge("D5A", playerCharge))->ignore
    run.log(200.0, charge("D58", droneCharge))->ignore
    run.log(300.0, tether(drone, linkTarget))->ignore
    run.log(500.0, cast("7AC2", kaliya))->empty
  })
})

[
  ("Ring without later cleanup", cast("7AC2", kaliya)),
  ("cleanup without Ring", cast("7AC5", kaliya)),
  ("observed combat exit", "260 104:0:0:0:1"),
  ("wipe", "Director 21:80034E6C:4000000F:B5D:00:00:00"),
]->Array.forEach(((boundary, line)) => {
  Vitest.verify(`does not reuse a prior Ring decision after ${boundary}`, () => {
    let run = enter()
    run.log(10.0, "260 104:0:0:0:0")->ignore
    run.log(20.0, "260 104:0:1:0:1")->ignore
    chargePair(run, 100.0, ())
    run.log(500.0, line)->ignore
    run.log(1000.0, cast("7AC2", kaliya))->empty
    chargePair(run, 1500.0, ())
    equal(run.log(2000.0, cast("7AC2", kaliya)).alerts->Array.length, 1)
  })
})

[(player, "D5B", 0), (drone, "D59", 0), (decoy, "D59", 1)]->Array.forEach(((
  chargedActor,
  effectId,
  alertCount,
)) => {
  Vitest.verify(
    `keeps the Ring decision only if its participants were not recharged (${chargedActor.id})`,
    () => {
      let run = enter()
      chargePair(run, 100.0, ())
      // A newer opposite charge invalidates the old charge even if removal was missed.
      run.log(500.0, charge(effectId, chargedActor))->ignore
      equal(run.log(1000.0, cast("7AC2", kaliya)).alerts->Array.length, alertCount)
    },
  )
})

[("D5B", player, "drone"), ("D59", drone, "player")]->Array.forEach(((effectId, target, label)) => {
  Vitest.verify(
    `requires the next tether's ${label} charge when the prior Ring and cleanup were missed`,
    () => {
      let run = enter()
      chargePair(run, 100.0, ())
      run.log(500.0, charge(effectId, target))->ignore
      run.log(600.0, tether(drone, player))->ignore
      run.log(1000.0, cast("7AC2", kaliya))->empty
    },
  )
})

Vitest.verify(
  "keeps a Ring decision when the same tether is observed again without new charge evidence",
  () => {
    let run = enter()
    chargePair(run, 100.0, ())
    run.log(500.0, tether(drone, player))->ignore
    matches(run.log(1000.0, cast("7AC2", kaliya)).alerts, [cue("pushIntoSafeSpot", 1000)])
  },
)

[(10099.0, 1), (10100.0, 0)]->Array.forEach(((ringAt, alertCount)) => {
  Vitest.verify(
    "respects the observed charge deadline if Ring and cleanup were both missed (" ++
    Float.toString(ringAt) ++ " ms)",
    () => {
      let run = enter()
      // The player's charge ends at 10100, earlier than the drone's.
      chargePair(run, 100.0, ())
      equal(run.log(ringAt, cast("7AC2", kaliya)).alerts->Array.length, alertCount)
    },
  )
})
