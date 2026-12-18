open OrthosFixture

module Shared = {
  // Session validation admits only string and number substitution values.
  external substitutions: option<RuleTask.values> => option<ContentRuntime.values> = "%identity"
  let enter = (zone, job) => {
    let sourceId = "orthos"
    let routes = entries->Array.map((entry): EncounterRouter.route => {
      id: entry.id,
      zoneIds: entry.zoneIds,
      encounter: raw(entry.encounter),
    })
    let state = ref(EncounterRouter.create(routes, sourceId, Some({logLanguage: "ko"})))
    let send = input => {
      let order = {
        "sourceId": sourceId,
        "sequence": state.contents.session.sequence->Option.getOr(0.0) +. 1.0,
      }
      let result = EncounterRouter.router.step(state.contents, merge(input, order))
      state := result.state
      result.state.session
    }
    send({"kind": "zoneSnapshot", "zoneId": zone, "elapsedMs": 0})->ignore
    send({
      "kind": "playerSnapshot",
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
      "elapsedMs": 1,
    })->ignore
    (elapsedMs, line) => send(merge(Input.log(0.0, elapsedMs, line), {"imported": false}))
  }
  let pylon = "SystemLogMessage 29:80000001:1C4D:0:0:0"

  Vitest.verify("Eureka Orthos reconciles shared and local rules on a floor change", () => {
    let log = enter("44B", 21)
    let gancanagh = boss("간카나")
    let sawtooth = actor("40000002", "오르토스 톱날이빨")
    matches(log(100.0, pylon).alerts, [{"contentId": prefix, "messageKey": "pylonActive"}])
    matches(
      log(200.0, cast("7AF7", gancanagh)).alerts,
      [{"contentId": prefix ++ "-01-10", "messageKey": "global.aoe"}],
    )
    log(300.0, "Territory 01:44C:Eureka Orthos")->ignore
    log(400.0, cast("7AF7", gancanagh))->empty
    matches(log(500.0, pylon).alerts, [{"contentId": prefix, "messageKey": "pylonActive"}])
    matches(
      log(600.0, cast("7E93", sawtooth)).alerts,
      [{"contentId": prefix ++ "-11-20", "messageKey": "global.goFront"}],
    )
  })
  Vitest.verify(
    "Eureka Orthos replaces the upper floor rules while retaining shared triggers",
    () => {
      let log = enter("450", 21)
      let sprite = boss("오르토스 얼음 정령")
      let excalibur = actor("40000002", "투신 엑스칼리버")
      matches(
        log(100.0, cast("7EF0", sprite)).alerts,
        [{"contentId": prefix ++ "-51-60", "messageKey": "global.getOut"}],
      )
      log(200.0, "Territory 01:454:Eureka Orthos")->ignore
      log(300.0, cast("7EF0", sprite))->empty
      matches(log(400.0, pylon).alerts, [{"contentId": prefix, "messageKey": "pylonActive"}])
      matches(
        log(500.0, cast("7A60", excalibur)).alerts,
        [{"contentId": prefix ++ "-91-100", "messageKey": "global.getUnder"}],
      )
    },
  )
  Vitest.verify("Eureka Orthos suppresses repeat mimic spawns for one second", () => {
    let log = enter("454", 21)
    let spawn = "AddCombatant 03:40000001:미믹:00:60:0000:0::2566:1:100:100:0:0:0:0:0:0:0:0"
    matches(log(100.0, spawn).alerts, [cue("mimicSpawned", 100.0)])
    log(1099.0, spawn)->empty
    matches(log(1100.0, spawn).alerts, [cue("mimicSpawned", 1100.0)])
  })
  [21, 24]->Array.forEach(job =>
    Vitest.verify(
      "Eureka Orthos advises interruption according to job " ++ Int.toString(job),
      () => {
        let log = enter("44B", job)
        [
          (100.0, cast("801E", boss("미믹")), "interruptMimic"),
          (200.0, cast("7FCB", actor("40000002", "메라시디안 클론")), "interruptClone"),
        ]->Array.forEach(((at, line, key)) => equal(keys(log(at, line)), job == 21 ? [key] : []))
      },
    )
  )
  Vitest.verify("Eureka Orthos calls Wild Horn only for the local target", () => {
    let log = enter("44B", 21)
    let behemoth = boss("오르토스 베히모스")
    log(100.0, castOn("7E7C", behemoth, other))->empty
    matches(
      log(200.0, castOn("7E7C", behemoth, player)).alerts,
      [{"contentId": prefix ++ "-01-10", "messageKey": "global.knockback"}],
    )
  })
  [
    ("1C36", "14", "Lethargy duplicate", "슬로우가 중복"),
    ("1C36", "23", "Raising duplicate", "리레이즈 중복"),
    ("282F", "03", "Onion Knight duplicate", "양파 기사 중복"),
    ("282F", "04", "??? duplicate", "??? 중복"),
  ]->Array.forEach(((id, param, english, korean)) =>
    asyncTest(
      "Eureka Orthos translates duplicate item " ++ id ++ "/" ++ param,
      {timeout: 5000},
      async () => {
        let log = enter("44B", 21)
        let alerts = log(
          100.0,
          "SystemLogMessage 29:80000001:" ++ id ++ ":0:" ++ param ++ ":0",
        ).alerts
        let alert = alerts->Array.get(0)->Option.getOrThrow
        matches(alerts, [{"contentId": prefix, "severity": "info", "dueMs": 100}])
        let translator = await ContentRuntime.createI18n("en", registration(prefix).catalogs)
        [("en", english), ("ko", korean)]->Array.forEach(
          ((language, text)) =>
            [alert.messageKey, alert.speechKey->Option.getOrThrow]->Array.forEach(
              key =>
                matches(
                  ContentRuntime.translate(
                    translator,
                    key,
                    Some({language, values: ?substitutions(alert.values)}),
                  ),
                  {"text": text},
                ),
            ),
        )
      },
    )
  )
}

module Early = {
  let twintania = boss("Twintania's Clone")
  let chimera = actor("40000002", "Servomechanical Chimera 14X")
  let observations = [
    ("11-20", "7E93", "Orthos Sawtooth", "global.goFront"),
    ("21-30", "7EA5", "Lesser Orthos Dragon", "global.awayFromFront"),
    ("21-30", "7E9D", "Orthoknight", "global.getOut"),
    ("21-30", "7EAC", "Orthos Vanara", "global.getOut"),
    ("21-30", "7EAB", "Orthos Brobinyak", "global.awayFromFront"),
    ("21-30", "7C65", "Tiamat's Clone", "getMiddle"),
    ("21-30", "7C63", "Tiamat's Clone", "global.sides"),
    ("31-40", "7EB5", "Orthos Mirrorknight", "global.lookAway"),
    ("31-40", "7F25", "Orthospider", "global.outOfMelee"),
    ("31-40", "7EC0", "Orthonaga", "global.awayFromFront"),
    ("31-40", "7EB8", "Orthotaur", "global.getOut"),
    ("31-40", "7EB7", "Orthotaur", "global.awayFromFront"),
    ("31-40", "8193", "Phantom Orthoray", "global.getBehind"),
    ("31-40", "7EB4", "Phantom Orthoray", "global.getOut"),
    ("31-40", "7EBB", "Orthochimera", "global.getOut"),
    ("31-40", "7EBC", "Orthochimera", "global.getUnder"),
    ("31-40", "7AEB", "Twintania's Clone", "global.knockback"),
    ("41-50", "8198", "Orthos Bergthurs", "global.goFront"),
    ("41-50", "7ECC", "Orthos Kelpie", "global.getOut"),
    ("41-50", "7ED9", "Orthos Goobbue", "global.getBehind"),
    ("41-50", "7EC4", "Orthos Gelato", "global.getOut"),
    ("41-50", "7ED3", "Orthos Hoarhound", "global.breakLineOfSight"),
    ("41-50", "7C75", chimera.name, "global.goRight"),
    ("41-50", "7C77", chimera.name, "global.goLeft"),
    ("41-50", "7C6B", chimera.name, "outThenIn"),
    ("41-50", "7C6C", chimera.name, "inThenOut"),
  ]
  observations->Array.forEach(((floor, id, name, messageKey)) =>
    Vitest.verify("Eureka Orthos " ++ floor ++ " observes cast " ++ id ++ " from " ++ name, () => {
      let run = enter(floor, ())
      run.log(100.0, cast(id, boss("Other")))->empty
      matches(run.log(200.0, cast(id, boss(name))).alerts, [alarm(messageKey, 200.0)])
    })
  )

  [Jobs.jobIds.war, Jobs.jobIds.whm]->Array.forEach(job =>
    Vitest.verify(
      "Eureka Orthos checks Diamondback interrupt eligibility for job " ++ Int.toString(job),
      () => {
        let run = enter("21-30", ~job, ~language="ko", ())
        let caster = boss("오르토스 장갑드래곤")
        let alerts = run.log(100.0, cast("7EAF", caster)).alerts
        matches(
          alerts,
          job == Jobs.jobIds.war
            ? [{"messageKey": "global.interruptTarget", "values": {"target": caster.name}}]
            : [],
        )
      },
    )
  )
  [(Jobs.jobIds.war, "global.interruptOrOut"), (Jobs.jobIds.whm, "global.getOut")]->Array.forEach(((
    job,
    message,
  )) =>
    Vitest.verify("Eureka Orthos calls Quake with the job's available response " ++ message, () => {
      let run = enter("41-50", ~job, ~language="ko", ())
      matches(
        run.log(100.0, cast("7ED6", boss("오르토스 아케론"))).alerts,
        [{"messageKey": message, "severity": "alert"}],
      )
    })
  )
  [("7C6F", "outThenIn"), ("7C70", "inThenOut")]->Array.forEach(((id, message)) =>
    Vitest.verify("Eureka Orthos calls " ++ id ++ " two seconds after receipt", () => {
      let run = enter("41-50", ())
      run.log(1000.0, cast(id, chimera))->empty
      run.tick(2999.0)->empty
      matches(run.tick(3000.0).alerts, [cue(message, 3000.0)])
    })
  )
  Vitest.verify("Eureka Orthos keeps Chimera and Cacophony tethers personal and distinct", () => {
    let run = enter("41-50", ())
    [
      "Tether 23:40000002:Servomechanical Chimera 14X:10000002:Other:0000:0000:0039:0:0:0",
      "Tether 23:40000003:Cacophony:10000002:Other:0000:0000:0011:0:0:0",
      "Tether 23:40000003:Cacophony:10000001:Player:0000:0000:0039:0:0:0",
      "Tether 23:40000002:Servomechanical Chimera 14X:10000001:Player:0000:0000:0039:0:0:0",
      "Tether 23:40000003:Cacophony:10000001:Player:0000:0000:0011:0:0:0",
    ]->Array.forEachWithIndex((line, index) =>
      run.log(Int.toFloat(index + 1) *. 100.0, line)->ignore
    )
    matches(
      run.alerts,
      [
        {"messageKey": "awayFromBoss", "severity": "alert", "dueMs": 400},
        {"messageKey": "orbOnYou", "severity": "info", "dueMs": 500},
      ],
    )
  })
  [("31-40", "7AEC", twintania), ("41-50", "7C6F", chimera)]->Array.forEach(((floor, id, source)) =>
    Vitest.verify(
      "Eureka Orthos clears delayed floor " ++ floor ++ " warnings on combat reset",
      () => {
        let cast = duration(id, source, None, 4.0)
        [
          ("260 104:0:0:0:0", "260 104:0:1:0:1"),
          ("260 104:0:1:0:1", "260 104:0:0:0:1"),
          ("260 104:0:1:0:1", "Director 21:80034E6C:4000000F:B5D:00:00:00"),
          ("260 104:0:1:0:1", "Director 21:80034E6C:40000010:B5D:00:00:00"),
        ]->Array.forEach(
          ((before, reset)) => {
            let run = enter(floor, ())
            run.log(100.0, before)->ignore
            run.log(1000.0, cast)->ignore
            run.log(1500.0, reset)->ignore
            run.tick(4000.0)->ignore
            equal(run.alerts, [])
          },
        )
      },
    )
  )
  Vitest.verify("Eureka Orthos calls Whei Morn and Kneeling Snath for the local recipient", () => {
    let tiamat = enter("21-30", ~language="ko", ())
    tiamat.log(100.0, "TargetIcon 1B:10000002:Other:0000:0000:00C5:0000:0000:0000")->ignore
    tiamat.log(200.0, "TargetIcon 1B:10000001:Player:0000:0000:00C5:0000:0000:0000")->ignore
    let empuse = enter("31-40", ~language="ko", ())
    let caster = boss("오르토스 엠푸사")
    empuse.log(100.0, castOn("7EC1", caster, other))->ignore
    empuse.log(200.0, castOn("7EC1", caster, player))->ignore
    matches(tiamat.alerts, [cue("chasingPuddles", 200.0)])
    matches(empuse.alerts, [cue("global.knockback", 200.0)])
  })
  Vitest.verify(
    "Eureka Orthos calls Twister a second before cast end and cancels when leaving",
    () => {
      let run = enter("31-40", ())
      let cast = duration("7AEC", twintania, None, 4.0)
      run.log(1000.0, cast)->ignore
      run.tick(3999.0)->empty
      matches(run.tick(4000.0).alerts, [cue("twisters", 4000.0)])
      run.log(5000.0, cast)->ignore
      run.log(6000.0, "Territory 01:44F:Next floor")->ignore
      run.tick(8000.0)->empty
    },
  )
  [("single", ({}: Input.aim)), ("area", {targetIndex: 1.0, targetCount: 2.0})]->Array.forEach(((
    kind,
    options,
  )) =>
    Vitest.verify(
      "Eureka Orthos recognizes Twisting Dive impact from a " ++ kind ++ " action",
      () => {
        let run = enter("31-40", ())
        matches(run.log(1000.0, cast("7AEF", twintania)).alerts, [cue("divebomb", 1000.0)])
        run.tick(2000.0)->empty
        matches(
          run.log(2200.0, Input.action("7AEF", twintania, Some(options))).alerts,
          [cue("twisters", 2200.0)],
        )
        matches(
          run.log(9000.0, Input.action("7AEF", twintania, Some(options))).alerts,
          [cue("twisters", 9000.0)],
        )
      },
    )
  )
}

module Late = {
  let enter = (~job=Jobs.jobIds.war, ~language="en", ()) => enterFloor("91-100", language, ~job, ())
  let excalibur = boss("Excalibur")
  let observations = [
    ("81B0", "Orthos Mining Drone", "global.getBehind"),
    ("806D", "Orthosystem γ", "global.getOut"),
    ("806C", "Orthosystem γ", "global.getIn"),
    ("8074", "Orthosystem α", "global.getBehind"),
    ("806A", "Orthodrone", "global.getOut"),
    ("8084", "Orthos Motherbit", "global.awayFromFront"),
    ("8099", "Servomechanical Orthotaur", "global.awayFromFront"),
    ("809A", "Servomechanical Orthotaur", "global.getOut"),
    ("808A", "Servomechanical Orthochimera", "global.goLeft"),
    ("808B", "Servomechanical Orthochimera", "global.goRight"),
    ("808C", "Servomechanical Orthochimera", "global.goFront"),
    ("808D", "Servomechanical Orthochimera", "global.getOut"),
    ("808E", "Servomechanical Orthochimera", "global.getUnder"),
    ("8070", "Orthos Mithridates", "global.getBehind"),
    ("8093", "Orthos Sphinx", "global.lookAway"),
    ("8091", "Orthos Sphinx", "global.getBehind"),
    ("807D", "Orthonaught", "global.awayFromFront"),
    ("8080", "Orthos Fitter", "global.lookAway"),
    ("7A60", "Excalibur", "global.getUnder"),
    ("7A5F", "Excalibur", "global.getOut"),
    ("7A65", "Excalibur", "global.getBehind"),
  ]
  observations->Array.forEach(((id, name, message)) =>
    Vitest.verify("Eureka Orthos 91–100 observes " ++ id ++ " only from " ++ name, () => {
      let run = enter()
      run.log(100.0, cast(id, boss("Wrong caster")))->empty
      matches(run.log(200.0, cast(id, boss(name))).alerts, [alarm(message, 200.0)])
    })
  )
  [(Jobs.jobIds.war, "global.interruptOrOut"), (Jobs.jobIds.whm, "global.getOut")]->Array.forEach(((
    job,
    message,
  )) =>
    Vitest.verify("Eureka Orthos uses the localized High Voltage response " ++ message, () => {
      let run = enter(~job, ~language="ko", ())
      let source = actor("40000002", "오르토스 시스템 γ")
      let alerts = run.log(100.0, cast("806E", source)).alerts
      matches(alerts, [alarm(message, 100.0)])
      let values =
        job == Jobs.jobIds.war ? Some(Dict.fromArray([("target", raw(source.name))])) : None
      equal(alerts->Array.get(0)->Option.flatMap(alert => alert.values), values)
    })
  )
  Vitest.verify(
    "Eureka Orthos distinguishes Pounce Errant recipients including a missing target",
    () => {
      let run = enter()
      let source = actor("40000003", "Orthos Zaghnal")
      matches(
        run.log(100.0, castOn("8078", source, player)).alerts,
        [cue("global.awayFromGroup", 100.0)],
      )
      matches(
        run.log(200.0, castOn("8078", source, other)).alerts,
        [{"messageKey": "global.awayFromPlayer", "dueMs": 200, "values": {"player": other.name}}],
      )
      matches(run.log(300.0, cast("8078", source)).alerts, [cue("global.spread", 300.0)])
    },
  )
  [
    ("D52", "7A75", "getHitByIce", "getHitByIce", "avoidLines"),
    ("D53", "7A76", "getHitByFire", "avoidLines", "getHitByFire"),
  ]->Array.forEach(((status, divide, opposite, flame, frost)) =>
    Vitest.verify(
      "Eureka Orthos keeps the local temperature " ++ status ++ " for all Excalibur casts",
      () => {
        let run = enter()
        matches(run.log(100.0, cast("7A79", excalibur)).alerts, [cue("global.aoe", 100.0)])
        run.log(200.0, effect(status, excalibur, player, 30.0))->ignore
        [
          (1000.0, divide, opposite),
          (5000.0, "7A61", flame),
          (9000.0, "7A62", frost),
        ]->Array.forEach(
          ((at, id, message)) =>
            matches(run.log(at, cast(id, excalibur)).alerts, [alarm(message, at)]),
        )
      },
    )
  )
  Vitest.verify("Eureka Orthos clears temperature on a new Paradoxum without a player gain", () => {
    let run = enter()
    run.log(100.0, effect("D52", excalibur, player, 30.0))->ignore
    matches(run.log(500.0, cast("7A75", excalibur)).alerts, [{"messageKey": "getHitByIce"}])
    run.log(1000.0, cast("7A79", excalibur))->ignore
    run.log(1200.0, effect("D53", excalibur, other, 30.0))->ignore
    run.log(1500.0, cast("7A76", excalibur))->empty
    matches(run.log(2000.0, cast("7A61", excalibur)).alerts, [cue("checkTemperature", 2000.0)])
    matches(run.log(2500.0, cast("7A62", excalibur)).alerts, [cue("checkTemperature", 2500.0)])
    run.log(3000.0, effect("D53", excalibur, player, 30.0))->ignore
    matches(run.log(3800.0, cast("7A76", excalibur)).alerts, [{"messageKey": "getHitByFire"}])
  })
  Vitest.verify(
    "Eureka Orthos stops using a temperature after it expires without a new gain",
    () => {
      let run = enter()
      run.log(100.0, effect("D52", excalibur, player, 2.0))->ignore
      matches(run.log(2099.0, cast("7A75", excalibur)).alerts, [{"messageKey": "getHitByIce"}])
      run.log(2100.0, cast("7A76", excalibur))->empty
      matches(run.log(2200.0, cast("7A61", excalibur)).alerts, [{"messageKey": "checkTemperature"}])
    },
  )
  [
    "StatusRemove 1E:D52:Effect:0.00:" ++
    excalibur.id ++
    ":" ++
    excalibur.name ++
    ":" ++
    player.id ++
    ":" ++
    player.name ++ ":00:50000:50000",
    "260 104:0:0:0:1",
    "Director 21:80034E6C:4000000F:B5D:00:00:00",
    "Director 21:80034E6C:40000010:B5D:00:00:00",
  ]->Array.forEachWithIndex((boundary, index) =>
    Vitest.verify("Eureka Orthos drops temperature on boundary " ++ Int.toString(index + 1), () => {
      let run = enter()
      run.log(50.0, "260 104:0:1:0:1")->ignore
      run.log(100.0, effect("D52", excalibur, player, 30.0))->ignore
      run.log(500.0, boundary)->ignore
      run.log(1000.0, cast("7A75", excalibur))->empty
    })
  )
}
