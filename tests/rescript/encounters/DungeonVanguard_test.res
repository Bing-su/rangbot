open EncounterScenario

let registration = registration("dt-dungeon-vanguard")
let enter = language => start(registration, "vanguard", "4AE", language)
let verify = (title, run) => check("vanguard", title, run)
let verifyAsync = (title, run) => checkAsync("vanguard", title, run)

let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
verify("realigns the first Syntheslither with either variant and repeats only on 8EE3", () => {
  let run = enter(None)
  let boss: Input.actor = {id: "40000001", name: "Zander the Snakeskinner"}
  let nextSyntheslither = () => remaining(run, "/syntheslither-35543")
  run.log(1000.0, Input.action("8EE0", boss, None))->ignore
  let entered = run.log(46000.0, Input.action("8EE8", boss, None))
  equal(observedPhase(entered), Some("zander/transformed-rotation"))
  equal(nextSyntheslither(), 8200.0)
  run.log(127100.0, Input.action("8EE8", boss, None))->ignore
  equal(nextSyntheslither(), 9300.0)
  run.log(129300.0, Input.action("8EE3", boss, None))->ignore
  equal(nextSyntheslither(), 8200.0)
})

[
  ("en", "Zander the Snakeskinner", "8EE0", true, 24200.0),
  ("ko", "뱀영혼 잔더", "8EE2", true, 5000.0),
  ("en", "Zander the Snakeskinner", "8EE2", false, 5000.0),
]->Array.forEach(((language, name, signal, opening, remainingMs)) =>
  verify(
    `enters the second schedule with the ${language} combatant name ${name} and signal ${signal}`,
    () => {
      let run = enter(Some(language))
      if opening {
        run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:1335:F")->ignore
      }
      run.tick(40000.0)->ignore
      equal(
        run.upcoming()->Array.some(({id}) => id->String.endsWith("/soulbane-saber-1-30476")),
        opening,
      )
      let boss: Input.actor = {id: "40000001", name}
      let transformed = run.log(50000.0, Input.action(signal, boss, None))
      equal(observedPhase(transformed), Some("zander/transformed"))
      partial(
        run.upcoming()
        ->Array.find(({id}) => id->String.endsWith("/targetable-35242"))
        ->Option.getOrThrow,
        {"remainingMs": remainingMs},
      )
      equal(run.upcoming()->Array.some(({id}) => id->String.includes("/opening/")), false)
      run.log(51000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
      equal(run.upcoming(), [])
    },
  )
)

[
  ("1333", "commander/arena"),
  ("1334", "protector/arena"),
  ("1335", "zander/opening"),
]->Array.forEach(((seal, phase)) =>
  verify(`recovers arena ${seal} after the sealing announcement was missed`, () => {
    let run = enter(None)
    let recovered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(recovered), Some(phase))
  })
)

[
  ("en", "Vanguard Sentry R8", "Dodge North/South line cleaves", "Spread + dodge grid cleaves"),
  (
    "ko",
    "뱅가드 보초병 R8",
    "남/북쪽 직선 장판 피하기",
    "산개 + 격자 장판 피하기",
  ),
]->Array.forEach(((language, name, first, later)) =>
  verifyAsync(`distinguishes the first Rush from later casts in ${language}`, async () => {
    let run = enter(Some(language))
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:1333:F")->ignore
    let rush = Input.cast("8ED9", {id: "40000001", name}, None, None)
    partial(
      run.log(2000.0, rush).alerts,
      [
        {
          "messageKey": "dodgeNorthSouth",
          "dueMs": 2000.0,
          "durationMs": 6000.0,
          "severity": "alert",
        },
      ],
    )
    equal(run.log(2999.0, rush).alerts, [])
    partial(
      run.log(3000.0, rush).alerts,
      [
        {
          "messageKey": "spreadAndDodgeGrid",
          "dueMs": 3000.0,
          "durationMs": 6000.0,
          "severity": "alert",
        },
      ],
    )
    run.log(4000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    run.log(5000.0, "SystemLogMessage 29:80000001:7DC:0:1333:F")->ignore
    partial(run.log(6000.0, rush).alerts, [{"messageKey": "dodgeNorthSouth"}])
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(translated(i18n, "dodgeNorthSouth", None), Some(first))
    equal(translated(i18n, "spreadAndDodgeGrid", None), Some(later))
  })
)

verify("warns only the Acceleration Bomb target five seconds before expiry", () => {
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
  let boss: Input.actor = {id: "40000001", name: "Protector"}
  run.log(1000.0, Input.gain("EDA", boss, other, Some("00"), Some(15.0)))->ignore
  run.log(2000.0, Input.gain("EDA", boss, player, Some("00"), Some(15.0)))->ignore
  equal(run.tick(11999.0).alerts, [])
  partial(
    run.tick(12000.0).alerts,
    [
      {
        "messageKey": "global.stopMoving",
        "dueMs": 12000.0,
        "countdownMs": 5000.0,
        "durationMs": 5000.0,
        "severity": "alarm",
      },
    ],
  )
  run.log(20000.0, Input.gain("EDA", boss, player, Some("00"), Some(15.0)))->ignore
  run.log(22000.0, "SystemLogMessage 29:80000001:7DC:0:1334:F")->ignore
  equal(run.tick(30000.0).alerts, [])
})

verify(
  "the countdown resets Rush without an unseal, the seal confirmation keeps progression",
  () => {
    let run = enter(None)
    let rush = Input.cast("8ED9", {id: "40000001", name: "Vanguard Sentry R8"}, None, None)
    run.log(1000.0, rush)->ignore
    run.log(2000.0, "SystemLogMessage 29:80000001:7DC:0:1333:F")->ignore
    partial(run.log(4000.0, rush).alerts, [{"messageKey": "dodgeNorthSouth"}])
    run.log(17000.0, "SystemLogMessage 29:80000001:7DD:0:1333:0")->ignore
    partial(run.log(18000.0, rush).alerts, [{"messageKey": "spreadAndDodgeGrid"}])
  },
)

verify("opening a room resets Rush progress without shortening its cooldown", () => {
  let run = enter(None)
  let rush = Input.cast("8ED9", {id: "40000001", name: "Vanguard Sentry R8"}, None, None)
  partial(run.log(1000.0, rush).alerts, [{"messageKey": "dodgeNorthSouth"}])
  run.log(1500.0, "SystemLogMessage 29:80000001:7DC:0:1333:F")->ignore
  equal(run.log(1999.0, rush).alerts, [])
  partial(run.log(2000.0, rush).alerts, [{"messageKey": "dodgeNorthSouth"}])
  equal(run.failures, [])
})
