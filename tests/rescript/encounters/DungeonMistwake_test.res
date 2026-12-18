open EncounterScenario

let registration = registration("dt-dungeon-mistwake")
let enter = language => start(registration, "mistwake", "522", language)
let verify = (title, run) => check("mistwake", title, run)
let verifyAsync = (title, run) => checkAsync("mistwake", title, run)

let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
verify("uses the observed first Catoblepas repeat before its nominal opening", () => {
  let run = enter(None)
  run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:14EA:F")->ignore
  let boss: Input.actor = {id: "40000001", name: "Treno Catoblepas"}
  run.log(124000.0, Input.action("A93F", boss, None))->ignore
  partial(
    run.upcoming()
    ->Array.find(({id}) => id->String.endsWith("/thunder-iii-11351"))
    ->Option.getOrThrow,
    {"remainingMs": 11100.0},
  )
})

[
  ("14EA", "catoblepas", "thunder-ii-10223", 7300.0),
  ("14EB", "amdusias", "thunderclap-concerto-20253", 10300.0),
  ("14EC", "griffin", "high-volts-30229", 7900.0),
]->Array.forEach(((seal, boss, event, remainingMs)) =>
  verify(`recovers arena ${seal} at its seal and closes on unseal`, () => {
    let run = enter(None)
    let entered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(entered), Some(boss ++ "/arena"))
    partial(
      run.upcoming()->Array.find(({id}) => id->String.endsWith("/" ++ event))->Option.getOrThrow,
      {"remainingMs": remainingMs},
    )
    run.log(17000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.upcoming(), [])
  })
)

[
  ("en", "Treno Catoblepas", "Point laser away from rocks"),
  ("ko", "트레노 카토블레파스", "레이저가 바위를 향하지 않게 하기"),
]->Array.forEach(((language, name, text)) =>
  verifyAsync(`warns the Ray of Lightning target and the party in ${language}`, async () => {
    let run = enter(Some(language))
    let boss: Input.actor = {id: "40000001", name}
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": 19.0,
      }),
    )->ignore
    partial(
      run.log(100.0, Input.cast("AF19", boss, Some(player), None)).alerts,
      [{"dueMs": 100.0, "messageKey": "pointLaserAwayFromRocks", "severity": "alert"}],
    )
    partial(
      run.log(200.0, Input.cast("AF19", boss, Some(other), None)).alerts,
      [
        {
          "dueMs": 200.0,
          "messageKey": "global.stackOnPlayer",
          "values": {"player": other.name},
          "severity": "alert",
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(translated(i18n, "pointLaserAwayFromRocks", None), Some(text))
  })
)
