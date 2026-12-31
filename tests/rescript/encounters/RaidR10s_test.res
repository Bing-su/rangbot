open RedHotSavageFixture
[
  ("B381", red, "global.bigAoe", "info"),
  ("B5AE", red, "global.bigAoe", "info"),
  ("B5D4", red, "flameFloaterSplit", "alert"),
  ("B5E3", blue, "getTower", "info"),
]->Array.forEach(((id, source, messageKey, severity)) =>
  check("r10s", `preserves ${id} static guidance`, () => {
    let result = driver().log(100.0, cast(id, ~source, ()))
    partial(
      result.alerts,
      [
        {
          "messageKey": messageKey,
          "severity": severity,
          "durationMs": 3000.0,
          "speechKey": messageKey,
        },
      ],
    )
    equal(result.contentFailures, [])
  })
)

[
  ("B381", "proteanMove", 3000.0),
  ("B5BF", "splitReverse", 8000.0),
  ("B5AE", "proteanStay", 3000.0),
]->Array.forEach(((id, messageKey, durationMs)) =>
  check("r10s", `recovers phase-dependent guidance from action ${id}`, () => {
    let test = driver()
    test.log(100.0, action(id, ~source=red, ()))->ignore
    partial(
      test.log(200.0, cast("B5E0", ~source=blue, ())).alerts,
      [{"messageKey": messageKey, "durationMs": durationMs, "dueMs": 200.0}],
    )
  })
)

[
  ("B381", "snaking-alley-oop-inferno-1", 12000.0),
  ("B5AE", "insane-air-2-insane-air-1", 14900.0),
]->Array.forEach(((id, next, delay)) =>
  check("r10s", `recovers the timeline from ${id} without its cast`, () => {
    let test = driver()
    test.log(100.0, action(id, ~source=red, ()))->ignore
    equal(remaining(test, `/${next}`), Some(delay))
  })
)

[
  ("en", "Out + Spread => Stack Near Blue"),
  ("ko", "밖으로 + 산개 => 블루 가까이 모이기"),
]->Array.forEach(((language, text)) =>
  checkAsync(
    "r10s",
    `retains recovered final-phase guidance in ${language} despite duplicate and earlier signals`,
    async () => {
      let test = driver()
      test.log(100.0, action("B5AE", ~source=red, ()))->ignore
      test.log(110.0, cast("B381", ()))->ignore
      test.log(120.0, action("B5BF", ~source=red, ()))->ignore
      test.log(130.0, cast("B5AE", ()))->ignore
      let alert = EncounterScenario.at(test.log(200.0, marker("0294", ())).alerts, 0)
      partial(alert, {"messageKey": "finalSpreadStack", "dueMs": 200.0, "severity": "alert"})
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(locale, alert.messageKey, None), Some(text))
      test.log(300.0, wipe)->ignore
      partial(test.log(400.0, marker("0294", ())).alerts, [{"messageKey": "global.spread"}])
    },
  )
)

check("r10s", "accepts distinct phase casts within a second and rejects the wrong source", () => {
  let test = driver()
  test.log(100.0, action("B5AE", ~source=blue, ()))->ignore
  partial(test.log(200.0, marker("0294", ())).alerts, [{"messageKey": "global.spread"}])
  test.log(300.0, cast("B381", ()))->ignore
  test.log(400.0, cast("B5D4", ()))->ignore
  partial(test.log(500.0, cast("B5E0", ~source=blue, ())).alerts, [{"messageKey": "splitReverse"}])
  test.log(600.0, cast("B5AE", ()))->ignore
  partial(test.log(700.0, marker("0294", ())).alerts, [{"messageKey": "finalSpreadStack"}])
})

check(
  "r10s",
  "collects both Divers' Dare casts before the delayed warning and resets the count",
  () => {
    let test = driver()
    test.log(100.0, cast("B5B8", ()))->ignore
    test.log(150.0, cast("B5B9", ~source=blue, ()))->ignore
    equal(test.tick(199.0).alerts, [])
    partial(
      test.tick(200.0).alerts,
      [{"messageKey": "global.bigAoe", "severity": "alert", "dueMs": 200.0}],
    )
    test.log(2000.0, cast("B5B9", ~source=blue, ()))->ignore
    partial(test.tick(2100.0).alerts, [{"messageKey": "global.aoe", "severity": "info"}])
    equal(test.tick(3000.0).alerts, [])
  },
)

["BBC", "BBD", "BBE", "D7B"]->Array.forEach(id =>
  check("r10s", `announces personal bait order ${id}`, () => {
    partial(
      driver().log(100.0, gain(id, ())).alerts,
      [{"messageKey": `baitOrder${id}`, "severity": "info"}],
    )
    equal(driver().log(100.0, gain(id, ~count="00", ~targetId="10FF0002", ())).alerts, [])
  })
)

check("r10s", "moves only the player who gains fire resistance down", () => {
  partial(
    driver().log(100.0, gain("B79", ())).alerts,
    [{"messageKey": "moveAway", "severity": "info"}],
  )
  equal(driver().log(100.0, gain("B79", ~count="00", ~targetId="10FF0002", ())).alerts, [])
})

[
  (19.0, "10FF0001", "global.sharedTankBusterOnYou", "alert"),
  (19.0, "10FF0002", "global.sharedTankBusterOnPlayer", "alert"),
  (24.0, "10FF0002", "global.sharedTankBusterOnPlayer", "alert"),
  (22.0, "10FF0002", "global.avoidTankCleave", "info"),
]->Array.forEach(((job, target, messageKey, severity)) =>
  check("r10s", `handles Hot Impact for job ${Driver.text(job)} / target ${target}`, () => {
    partial(
      driver(~job, ()).log(100.0, marker("0103", ~targetId=target, ())).alerts,
      [{"messageKey": messageKey, "severity": severity}],
    )
  })
)

[
  (24.0, "global.spread", "finalSpreadStack", "alert"),
  (22.0, "global.spread", "finalSpreadStack", "alert"),
  (19.0, "global.spread", "finalSpreadBuster", "info"),
]->Array.forEach(((job, normal, final, severity)) =>
  check(
    "r10s",
    `changes personal spread guidance in the final phase for job ${Driver.text(job)}`,
    () => {
      let test = driver(~job, ())
      partial(
        test.log(100.0, marker("0294", ())).alerts,
        [{"messageKey": normal, "severity": "info"}],
      )
      test.log(1000.0, cast("B5AE", ()))->ignore
      partial(
        test.log(1100.0, marker("0294", ())).alerts,
        [{"messageKey": final, "severity": severity}],
      )
      equal(test.log(1200.0, marker("0294", ~targetId="10FF0002", ())).alerts, [])
    },
  )
)

[
  ("10FF0001", "Player", "Self"),
  ("10FF0002", "Other Player", "Target"),
  ("E0000000", "", "Marker"),
]->Array.forEach(((targetId, name, suffix)) =>
  check("r10s", `preserves normal and final Pyrotation target wording for ${targetId}`, () => {
    let test = driver()
    partial(
      test.log(100.0, marker("029A", ~targetId, ~target=name, ())).alerts,
      [{"messageKey": `pyrotation${suffix}`, "severity": "alert", "values": {"player": name}}],
    )
    test.log(1000.0, cast("B5AE", ()))->ignore
    partial(
      test.log(1100.0, marker("029A", ~targetId, ~target=name, ())).alerts,
      [{"messageKey": `pyrotationFinal${suffix}`}],
    )
    let tank = driver(~job=19.0, ())
    tank.log(1000.0, cast("B5AE", ()))->ignore
    equal(tank.log(1100.0, marker("029A", ~targetId, ~target=name, ())).alerts, [])
  })
)

[
  ("3ED", None, "global.healerGroups"),
  ("3EE", None, "global.spread"),
  ("3EF", None, "waterStack"),
  ("3EF", Some("136E"), "waterStack"),
  ("3F0", None, "global.spread"),
  ("3F0", Some("136E"), "avoidWaterPlayers"),
  ("3F0", Some("136F"), "global.spread"),
]->Array.forEach(((count, debuff, messageKey)) =>
  check(
    "r10s",
    `uses Take-off count ${count} / debuff ${debuff->Option.getOr(
        "missing",
      )} without a personal-target filter`,
    () => {
      let test = driver()
      debuff->Option.forEach(effect => test.log(100.0, gain(effect, ()))->ignore)
      partial(
        test.log(200.0, gain("808", ~count, ~targetId="10FF0002", ())).alerts,
        [{"messageKey": messageKey, "severity": "info", "durationMs": 9000.0}],
      )
      equal(test.log(300.0, gain("808", ~count="3F1", ())).alerts, [])
    },
  )
)

[
  ("B5E0", None, "proteanStay", Some("stay"), 3000.0),
  ("B5DD", None, "proteanMove", Some("moveAway"), 3000.0),
  ("B5E0", Some("B381"), "proteanMove", Some("moveAway"), 3000.0),
  ("B5DD", Some("B381"), "proteanMove", Some("moveAway"), 3000.0),
  ("B5E0", Some("B5D4"), "splitReverse", None, 8000.0),
  ("B5DD", Some("B5D4"), "splitDoubleDip", None, 8000.0),
  ("B5E0", Some("B5AE"), "proteanStay", Some("stay"), 3000.0),
  ("B5DD", Some("B5AE"), "proteanMove", Some("moveAway"), 3000.0),
]->Array.forEach(((id, phase, first, second, durationMs)) =>
  check("r10s", `preserves Alley-oop ${id} in phase ${phase->Option.getOr("unknown")}`, () => {
    [None, Some("136E"), Some("136F")]->Array.forEach(
      debuff => {
        let test = driver()
        phase->Option.forEach(anchor => test.log(100.0, cast(anchor, ()))->ignore)
        debuff->Option.forEach(effect => test.log(200.0, gain(effect, ()))->ignore)
        partial(
          test.log(300.0, cast(id, ~source=blue, ())).alerts,
          debuff == Some("136E")
            ? []
            : [{"messageKey": first, "severity": "info", "durationMs": durationMs}],
        )
        let expected =
          debuff == Some("136E") || second == None
            ? []
            : [{"messageKey": second->Option.getOrThrow, "severity": "info"}]
        partial(test.log(400.0, action(id, ())).alerts, expected)
      },
    )
  })
)

[19.0, 24.0, 22.0]->Array.forEach(job =>
  check("r10s", `filters Deep Impact by job ${Driver.text(job)}, debuff and final phase`, () => {
    [false, true]->Array.forEach(
      final => {
        [None, Some("136E"), Some("136F")]->Array.forEach(
          debuff => {
            let test = driver(~job, ())
            if final {
              test.log(100.0, cast("B5AE", ()))->ignore
            }
            debuff->Option.forEach(effect => test.log(200.0, gain(effect, ()))->ignore)
            let expected =
              debuff == Some("136E") || (final && job != 19.0)
                ? []
                : [
                    {
                      "messageKey": job == 19.0 ? "baitBlueBuster" : "beNearBlue",
                      "severity": "info",
                    },
                  ]
            partial(test.log(300.0, cast("B5B7", ~source=blue, ())).alerts, expected)
          },
        )
      },
    )
  })
)

["136E", "136F"]->Array.forEach(id =>
  check("r10s", `collects and clears only personal ${id} targeting`, () => {
    let test = driver()
    equal(test.log(100.0, gain(id, ~count="00", ~targetId="10FF0002", ())).alerts, [])
    partial(
      test.log(200.0, gain(id, ())).alerts,
      [{"messageKey": id == "136E" ? "redTarget" : "blueTarget"}],
    )
    partial(
      test.log(300.0, cast("B5C4", ())).alerts,
      id == "136E" ? [{"messageKey": "baitHotAerial"}] : [],
    )
    partial(
      test.log(400.0, cast("B5C9", ())).alerts,
      id == "136F" ? [] : [{"messageKey": "cutbackBlaze"}],
    )
    test.log(500.0, lose(id, ()))->ignore
    equal(test.log(600.0, cast("B5C4", ())).alerts, [])
    partial(test.log(700.0, cast("B5C9", ())).alerts, [{"messageKey": "cutbackBlaze"}])
  })
)

["12DB", "12DC"]->Array.forEach(id =>
  check("r10s", `announces ${id} without changing the normal snaking filter`, () => {
    let test = driver()
    partial(
      test.log(100.0, gain(id, ())).alerts,
      [{"messageKey": id == "12DB" ? "redDebuff" : "blueDebuff", "severity": "info"}],
    )
    partial(test.log(200.0, cast("B5B7", ~source=blue, ())).alerts, [{"messageKey": "beNearBlue"}])
    equal(test.log(300.0, cast("B5C4", ())).alerts, [])
  })
)

["027B", "027C"]->Array.forEach(id =>
  check("r10s", `announces only the personal ${id} tether marker`, () => {
    partial(
      driver().log(100.0, marker(id, ())).alerts,
      [{"messageKey": id == "027B" ? "blueTether" : "redTether", "severity": "info"}],
    )
    equal(driver().log(100.0, marker(id, ~targetId="10FF0002", ())).alerts, [])
  })
)

check("r10s", "waits for Xtreme Spectacular's cast completion and cancels it on wipe", () => {
  let test = driver()
  test.log(100.0, cast("B5D9", ~source=red, ~seconds=8.0, ()))->ignore
  equal(test.tick(8099.0).alerts, [])
  partial(test.tick(8100.0).alerts, [{"messageKey": "xtremeSpectacular", "dueMs": 8100.0}])
  test.log(9000.0, cast("B5D9", ~source=red, ~seconds=8.0, ()))->ignore
  test.log(10000.0, wipe)->ignore
  equal(test.tick(18000.0).alerts, [])
})

check(
  "r10s",
  "does not guess a role-dependent assignment when the player job is unavailable",
  () => {
    [marker("0294", ()), marker("029A", ()), cast("B5B7", ~source=blue, ())]->Array.forEach(log => {
      let test = driver(~job=255.0, ())
      test.log(100.0, cast("B5AE", ()))->ignore
      let result = test.log(200.0, log)
      equal(result.alerts, [])
      partial(result.ruleTrace, [{"reason": "insufficientEvidence"}])
    })
  },
)

check("r10s", "matches localized bosses and rejects an unrelated source", () => {
  partial(
    driver(~job=24.0, ~logLanguage="ko", ()).log(
      100.0,
      cast("B5E3", ~source={...blue, name: "딥 블루"}, ()),
    ).alerts,
    [{"messageKey": "getTower"}],
  )
  equal(driver().log(100.0, cast("B5E3", ~source=red, ())).alerts, [])
})

["en", "ko"]->Array.forEach(language =>
  checkAsync("r10s", `interpolates player names and dynamic mechanics in ${language}`, async () => {
    let locale = await ContentRuntime.createI18n(language, registration.catalogs)
    [
      ("pyrotationFinalTarget", dict{"player": "Other Player"}),
      (
        "snakingPair",
        dict{
          "firstElement": "water",
          "firstMechanic": "protean",
          "secondElement": "fire",
          "secondMechanic": "stack",
        },
      ),
      ("snakingSwap", dict{"mechanic": "buster", "role": "tank"}),
      ("sickSwell", dict{"wave": "N", "avoid": "middle"}),
    ]->Array.forEach(
      ((key, values)) => {
        let values =
          values
          ->Dict.toArray
          ->Array.map(((id, value)) => (id, ContentRuntime.Text(value)))
          ->Dict.fromArray
        let translated = translatedMessage(locale, key, Some({language, values}))
        equal(translated->Option.isSome, true)
        equal(translated->Option.mapOr(false, text => /\{\{|\$t\(/->RegExp.test(text)), false)
      },
    )
  })
)

[
  ("en", "pyrotationSelf", "Stack on YOU"),
  ("en", "pyrotationTarget", "Stack on Other Player"),
  ("en", "pyrotationMarker", "Stack"),
  ("ko", "pyrotationSelf", "쉐어징 대상자"),
  ("ko", "pyrotationTarget", "Other Player 쉐어징"),
  ("ko", "pyrotationMarker", "쉐어"),
]->Array.forEach(((language, messageKey, text)) =>
  checkAsync("r10s", `preserves ${language}/${messageKey} text through global reuse`, async () => {
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(
      translatedMessage(
        i18n,
        messageKey,
        Some({values: dict{"player": ContentRuntime.Text("Other Player")}}),
      ),
      Some(text),
    )
  })
)

check("r10s", "calls the second Alley-oop hit once across target rows", () => {
  let run = driver()
  run.log(100.0, cast("B381", ()))->ignore
  let (primary, secondary) = Input.twoTargetRows("B5E0", blue, "1212")
  partial(run.log(200.0, secondary).alerts, [{"messageKey": "moveAway"}])
  equal(run.log(210.0, primary).alerts, [])
})

check("r10s", "a late second Dare does not turn the next solo wave into a double", () => {
  let run = driver()
  run.log(100.0, cast("B5B8", ()))->ignore
  partial(run.tick(200.0).alerts, [{"messageKey": "global.aoe"}])
  equal(run.log(201.0, cast("B5B9", ~source=blue, ())).alerts, [])
  run.log(1100.0, cast("B5B8", ()))->ignore
  partial(run.tick(1200.0).alerts, [{"messageKey": "global.aoe"}])
})

[("136E", "136F"), ("136F", "136E")]->Array.forEach(((old, current)) =>
  check(
    "r10s",
    "a late loss of " ++ old ++ " preserves the new " ++ current ++ " assignment",
    () => {
      let run = driver()
      run.log(100.0, gain(old, ()))->ignore
      run.log(200.0, gain(current, ()))->ignore
      run.log(300.0, lose(old, ()))->ignore
      run.log(400.0, lose(current, ~targetId="10FF0002", ()))->ignore
      if current == "136E" {
        partial(run.log(500.0, cast("B5C4", ())).alerts, [{"messageKey": "baitHotAerial"}])
      } else {
        equal(run.log(500.0, cast("B5C9", ())).alerts, [])
      }
    },
  )
)

check("r10s", "identical Dare rows count twice without moving either deadline", () => {
  let run = driver()
  let hit = cast("B5B8", ())
  run.log(100.0, hit)->ignore
  run.log(100.0, hit)->ignore
  run.log(180.0, hit)->ignore
  partial(run.tick(200.0).alerts, [{"messageKey": "global.bigAoe", "dueMs": 200.0}])
  run.log(1099.0, hit)->ignore
  run.log(1100.0, hit)->ignore
  partial(run.tick(1200.0).alerts, [{"messageKey": "global.aoe", "dueMs": 1200.0}])
  equal(run.failures, [])
})
