open EncounterScenario

let registration = registration("dt-dungeon-ihuykatumu")
let enter = language => start(registration, "ihuykatumu", "48F", language)
let verify = (title, run) => check("ihuykatumu", title, run)
let verifyAsync = (title, run) => checkAsync("ihuykatumu", title, run)

[
  ("132A", "punutiy", "hydrowave-10163", 1300.0),
  ("132B", "drowsie", "sow-20252", 10200.0),
  ("132C", "apollyon", "blade-30190", 4000.0),
]->Array.forEach(((seal, boss, event, remainingMs)) =>
  verify(`recovers arena ${seal} at its seal and closes on unseal`, () => {
    let run = enter(None)
    let recovered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(recovered), Some(boss ++ "/arena"))
    equal(remaining(run, "/" ++ event), Some(remainingMs))
    run.log(17000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.upcoming(), [])
  })
)

[
  ("en", "Apollyon", "Avoid Whirlwind star lines"),
  ("ko", "아폴리온", "회오리의 8방향 장판 피하기"),
]->Array.forEach(((language, name, expected)) =>
  verifyAsync(`keeps all three Windwhistle call times for ${language} logs`, async () => {
    let run = enter(Some(language))
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:132C:F")->ignore
    run.log(2000.0, Input.action("8E07", {id: "40000001", name}, None))->ignore
    equal(run.tick(8999.0).alerts, [])
    run.tick(9000.0)->ignore
    run.tick(17000.0)->ignore
    run.tick(25000.0)->ignore
    partial(
      run.alerts,
      [9000.0, 17000.0, 25000.0]->Array.map(
        dueMs => {"dueMs": dueMs, "messageKey": "avoidWhirlwindLines", "severity": "info"},
      ),
    )
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(translated(i18n, "avoidWhirlwindLines", None), Some(expected))
  })
)

verify("warns for the personal marker and suppresses duplicate ivy casts independently", () => {
  let run = enter(None)
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": "10000001",
      "playerName": "Player",
      "job": 19.0,
    }),
  )->ignore
  equal(run.log(1000.0, "TargetIcon 1B:10000002:Other:0000:0000:008B:0000:0000:0000").alerts, [])
  partial(
    run.log(1001.0, "TargetIcon 1B:10000001:Player:0000:0000:008B:0000:0000:0000").alerts,
    [{"messageKey": "moveAway", "dueMs": 1001.0, "severity": "info"}],
  )
  let ivy: Input.actor = {id: "40000001", name: "Ihuykatumu Ivy"}
  run.log(2000.0, Input.cast("8E7F", ivy, None, None))->ignore
  run.log(2001.0, Input.cast("8E7F", {...ivy, id: "40000002"}, None, None))->ignore
  run.log(2002.0, Input.cast("8E82", ivy, None, None))->ignore
  equal(run.tick(3999.0).alerts, [])
  partial(run.tick(4000.0).alerts, [{"messageKey": "avoidSmallIvy", "dueMs": 4000.0}])
  equal(run.tick(4001.0).alerts, [])
  partial(run.tick(4002.0).alerts, [{"messageKey": "avoidLargeIvy", "dueMs": 4002.0}])
})

verify("a fresh arena opening cancels outstanding work from the previous pull", () => {
  let run = enter(None)
  run.log(1000.0, Input.action("8E07", {id: "40000001", name: "Apollyon"}, None))->ignore
  run.log(1500.0, "SystemLogMessage 29:80000001:7DC:0:132C:F")->ignore
  equal(run.tick(8000.0).alerts, [])
  equal(run.tick(16000.0).alerts, [])
  equal(run.tick(24000.0).alerts, [])
})
