open EncounterScenario

let registration = registration("dt-dungeon-meso-terminal")
let enter = language => start(registration, "meso-terminal", "50C", language)
let verify = (title, run) => check("meso-terminal", title, run)
let verifyAsync = (title, run) => checkAsync("meso-terminal", title, run)

let player: Input.actor = {id: "10000001", name: "Player"}
let ally: Input.actor = {id: "10000002", name: "Ally"}
let surgeon: Input.actor = {id: "40000001", name: "Chirurgeon General"}
let remains: Input.actor = {id: "40000001", name: "Immortal Remains"}
let extra = (id, x, y, ~heading=0.0, ()) =>
  `263 107:40000001:${id}:${Float.toString(x)}:${Float.toString(y)}:0:${Float.toString(heading)}`
[
  ("1496", "chirurgeon", "no-man-s-land-10165", 1500.0),
  ("1497", "executioners", "shackles-of-fate-20225", 7500.0),
  ("1498", "remains", "memento-30199", 4900.0),
]->Array.forEach(((seal, arena, row, remainingMs)) =>
  verify(`recovers arena ${seal} on the seal and stops on unseal`, () => {
    let run = enter(None)
    let recovered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(recovered), Some(arena ++ "/arena"))
    equal(remaining(run, "/" ++ row), Some(remainingMs))
    run.log(17000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.upcoming(), [])
  })
)

verify("warns once per Turmoil even if a secondary target arrives first", () => {
  let run = enter(None)
  let hit = (index, target) =>
    Input.action(
      "AB26",
      remains,
      Some({actionSequence: "001A", targetCount: 2.0, targetIndex: index, target}),
    )
  partial(run.log(1000.0, hit(1.0, ally)).alerts, [{"messageKey": "direction.E"}])
  equal(run.log(1010.0, hit(0.0, player)).alerts, [])
  partial(
    run.log(2000.0, Input.action("AB27", remains, None)).alerts,
    [{"messageKey": "direction.W"}],
  )
})

verify("uses two unique sphere positions at the original one-second deadline", () => {
  let run = enter(None)
  let cast = Input.cast("AB1D", surgeon, None, None)
  run.log(1000.0, extra("AB1D", 260.0, 2.0, ()))->ignore
  run.log(1100.0, cast)->ignore
  run.log(1200.0, extra("AB1D", 260.0, 2.0, ()))->ignore
  run.log(1300.0, extra("AB1D", 260.0, 22.0, ()))->ignore
  equal(run.tick(2099.0).alerts, [])
  partial(run.tick(2100.0).alerts, [{"messageKey": "direction.E", "dueMs": 2100.0}])
  run.log(3000.0, cast)->ignore
  equal(run.tick(4000.0).alerts, [])
})

verify("tracks only a personal Executioner and retains the delayed flail warning", () => {
  let run = enter(None)
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 19.0,
    }),
  )->ignore
  let assigned: Input.actor = {id: "400000AB", name: "Pale Headsman"}
  let other: Input.actor = {id: "40000002", name: "Bloody Headsman"}
  run.log(1000.0, Input.cast("AA3D", {...assigned, id: "400000aB"}, Some(player), None))->ignore
  run.log(1100.0, Input.cast("AA3D", other, Some(ally), None))->ignore
  equal(run.log(1200.0, Input.cast("AA4B", other, None, None)).alerts, [])
  partial(
    run.log(1300.0, Input.cast("AA4C", assigned, None, None)).alerts,
    [{"messageKey": "global.getIn"}],
  )
  run.log(
    1400.0,
    Input.action("AA47", assigned, None)->String.replaceRegExp(/^21\|/, "22|"),
  )->ignore
  equal(run.tick(2399.0).alerts, [])
  partial(run.tick(2400.0).alerts, [{"messageKey": "avoidFlails", "dueMs": 2400.0}])
  partial(
    run.log(2500.0, Input.cast("AF38", assigned, None, None)).alerts,
    [{"messageKey": "interruptTarget", "values": {"name": "Pale Headsman"}}],
  )
})

[(24.0, "11F2", true), (23.0, "1441", true), (19.0, "1441", false)]->Array.forEach(((
  job,
  effectId,
  warns,
)) =>
  verify(`checks cleansing capability for job ${Float.toString(job)} and Doom ${effectId}`, () => {
    let run = enter(None)
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": job,
      }),
    )->ignore
    let hit = run.log(1000.0, Input.gain(effectId, surgeon, ally, None, None))
    partial(
      hit.alerts,
      warns
        ? [{"messageKey": "cleanseTarget", "severity": "alarm", "values": {"target": "Ally"}}]
        : [],
    )
  })
)

[
  ("en", "Immortal Remains", "Go West; Avoid small AoE"),
  ("ko", "어느 사람들의 기억", "서쪽으로 이동; 작은 장판 피하기"),
]->Array.forEach(((language, name, expected)) =>
  verifyAsync(
    `queries only Preserved Terrors before the first Bombardment deadline in ${language}`,
    async () => {
      let run = enter(Some(language))
      let boss: Input.actor = {id: "40000001", name}
      let effect = Input.gain("9F8", boss, player, None, None)
      equal(run.log(900.0, effect).positionRequests, [])
      run.log(1000.0, Input.cast("AB2D", boss, None, None))->ignore
      let request = run.request(Some(run.log(1100.0, effect)))
      partial(request, {"bnpcId": 18624.0})
      run.reply(
        1190.0,
        request,
        PositionQuery.Positions({
          positions: [
            {actorId: "40000002", bnpcId: 18624.0, sampledAtMs: 1170.0, x: -10.0, y: -13.0},
            {actorId: "40000003", bnpcId: 18624.0, sampledAtMs: 1170.0, x: 7.0, y: -10.0},
          ],
        }),
      )->ignore
      equal(run.tick(2099.0).alerts, [])
      let warning = run.tick(2100.0).alerts->Array.get(0)
      partial(
        warning->Option.getOrThrow,
        {"messageKey": "bombardmentSide", "dueMs": 2100.0, "values": {"direction": "W"}},
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, "bombardmentSide", alertValues(warning)), Some(expected))
      equal(run.log(2200.0, effect).positionRequests, [])
    },
  )
)

[(false, "bombardmentKnockback"), (true, "global.dirUnknown")]->Array.forEach(((
  conflicting,
  messageKey,
)) =>
  verify(
    `queries Impression from a cut start and handles conflicting north positions ${Bool.toString(
        conflicting,
      )}`,
    () => {
      let run = enter(None)
      run.log(1000.0, Input.action("AB29", remains, None))->ignore
      equal(run.tick(1999.0).positionRequests, [])
      let request = run.request(Some(run.tick(2000.0)))
      let positions: array<PositionQueryFields.sample> = [
        {actorId: "40000002", bnpcId: 18624.0, sampledAtMs: 2050.0, x: 17.0, y: -12.0},
      ]
      if conflicting {
        positions
        ->Array.push({
          actorId: "40000003",
          bnpcId: 18624.0,
          sampledAtMs: 2050.0,
          x: -17.0,
          y: -12.0,
        })
        ->ignore
      }
      let warning = run.reply(2100.0, request, PositionQuery.Positions({positions: positions}))
      partial(warning.alerts, [{"messageKey": messageKey}])
    },
  )
)

verify("waits 100 ms for both Keraunography headings and clears them after the call", () => {
  let run = enter(None)
  let laser = Input.cast("AB25", remains, None, None)
  run.log(1000.0, laser)->ignore
  run.log(1020.0, extra("AB25", 10.0, -12.0, ~heading=Math.Constants.pi *. 3.0 /. 4.0, ()))->ignore
  run.log(1030.0, extra("AB25", 0.0, -14.0, ~heading=Math.Constants.pi /. 2.0, ()))->ignore
  equal(run.tick(1099.0).alerts, [])
  partial(run.tick(1100.0).alerts, [{"messageKey": "direction.SE", "dueMs": 1100.0}])
  run.log(1150.0, extra("AB25", 0.0, -14.0, ~heading=Math.Constants.pi /. 2.0, ()))->ignore
  run.log(2100.0, Input.action("B078", remains, None))->ignore
  run.log(2200.0, laser)->ignore
  run.log(2220.0, extra("AB25", 10.0, -12.0, ~heading=Math.Constants.pi *. 3.0 /. 4.0, ()))->ignore
  equal(run.tick(2300.0).alerts, [])
})

verify("recognizes a Hellmaker by its NPC base ID for DPS", () => {
  let run = enter(None)
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 20.0,
    }),
  )->ignore
  equal(
    run.log(
      1000.0,
      "AddCombatant 03:40000001:Add:00:64:0000:00::48D2:1:100:100:0:0:0:0:0:0:0:0",
    ).alerts,
    [],
  )
  partial(
    run.log(
      1100.0,
      "AddCombatant 03:40000002:Add:00:64:0000:00::1:48D2:100:100:0:0:0:0:0:0:0:0",
    ).alerts,
    [{"messageKey": "killAdds"}],
  )
})

verify("a fresh arena opening cancels outstanding work from the previous pull", () => {
  let run = enter(None)
  run.log(1000.0, Input.action("AB29", remains, None))->ignore
  run.log(1500.0, "SystemLogMessage 29:80000001:7DC:0:1498:F")->ignore
  equal(run.tick(2000.0).positionRequests, [])
})

verify("late Impression rows cannot request a second position sample", () => {
  let run = enter(None)
  let (primary, late) = Input.twoTargetRows("AB29", remains, "1234")
  run.log(1000.0, primary)->ignore
  run.request(Some(run.tick(2000.0)))->ignore
  run.log(4000.0, late)->ignore
  equal(run.tick(5000.0).positionRequests, [])
})
