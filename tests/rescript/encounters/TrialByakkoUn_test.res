open EncounterTimelineScenario
type roleCase = {job: float, calls: bool}
type localeCase = {language: string, name: string, text: string}
let entry = registration("dt-trial-byakko-un")
let registration = entry
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let boss: Input.actor = {id: "40000001", name: "Byakko"}
let tiger: Input.actor = {id: "40000002", name: "Hakutei"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~job=JobIds.jobIds.pld->Int.toFloat, ~language="en", ()) => {
  let run = createDriver(registration, "byakko", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4D7")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run
}
let marker = (id, target: Input.actor) => {
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
}
[
  (Input.cast("9BFB", boss, Some(player), None), "global.tankCleaveOnYou", "alert"),
  (Input.cast("9C15", boss, None, None), "global.getIn", "alert"),
  (Input.cast("9BFC", boss, None, None), "global.getBehind", "alert"),
  (Input.cast("9BFD", boss, None, None), "global.aoe", "info"),
  (marker("0065", player), "dropBubble", "alert"),
  (Input.gain("5C9", boss, player, None, None), "pinkBubble", "alert"),
  (marker("0004", player), "puddlesOnYou", "alarm"),
]->Array.forEach(((line, messageKey, severity)) =>
  check("byakko-un", `preserves direct Byakko warning at receipt: ${Driver.text(line)}`, () => {
    partial(
      driver().log(500.0, line).alerts,
      [
        {
          "messageKey": messageKey,
          "speechKey": messageKey,
          "severity": severity,
          "dueMs": 500.0,
          "durationMs": 3000.0,
        },
      ],
    )
  })
)

(
  [
    {language: "en", name: "Byakko", text: "Provoke Boss"},
    {language: "ko", name: "백호", text: "보스 도발"},
  ]: array<localeCase>
)->Array.forEach(({language, name, text}) =>
  checkAsync(
    "byakko-un",
    `keeps the immediate and delayed tank swap calls in ${Driver.text(language)}`,
    async () => {
      let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ~language, ())
      let source: Input.actor = {...boss, name}
      let immediate = run.log(100.0, Input.cast("9C01", source, Some(other), None))
      partial(
        immediate.alerts,
        [{"messageKey": "provokeBoss", "speechKey": "provokeBoss", "dueMs": 100.0}],
      )
      equal(run.log(1000.0, Input.cast("9C01", source, Some(player), None)).alerts, [])
      equal(run.tick(12999.0).alerts, [])
      partial(run.tick(13000.0).alerts, [{"messageKey": "provokeBoss", "dueMs": 13000.0}])
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, "provokeBoss", None), Some(text))
    },
  )
)

(
  [
    {job: JobIds.jobIds.pld->Int.toFloat, calls: true},
    {job: JobIds.jobIds.blu->Int.toFloat, calls: true},
    {job: JobIds.jobIds.drg->Int.toFloat, calls: false},
  ]: array<roleCase>
)->Array.forEach(({job, calls}) =>
  check(
    "byakko-un",
    `calls the tiger add and second roar for supported roles (${Driver.text(job)})`,
    () => {
      let run = driver(~job, ())
      let add = run.log(100.0, "267 10B:00000000:80034E2B:02CE:48AE:5000:0:2:0:0")
      equal(add.alerts->Array.map(alert => alert.messageKey), calls ? ["tigerAdd"] : [])
      run.log(1000.0, Input.cast("9C19", tiger, None, None))->ignore
      equal(run.tick(15000.0).alerts, [])
      run.log(20000.0, Input.cast("9C19", tiger, None, None))->ignore
      equal(run.tick(33999.0).alerts, [])
      equal(
        run.tick(34000.0).alerts->Array.map(alert => alert.messageKey),
        calls ? ["tankLimitBreak"] : [],
      )
    },
  )
)

check("byakko-un", "withholds the delayed get-under call while marked for White Herald", () => {
  let run = driver()
  let clap = Input.cast("9BFE", boss, Some(boss), None)
  run.log(10.0, marker("0057", other))->ignore
  equal(run.log(50.0, clap).alerts, [])
  partial(run.tick(150.0).alerts, [{"messageKey": "global.getUnder", "dueMs": 150.0}])
  partial(run.log(200.0, marker("0057", player)).alerts, [{"messageKey": "awayFromGroup"}])
  run.log(300.0, clap)->ignore
  equal(run.tick(400.0).alerts, [])
  let (first, late) = Input.twoTargetRows("9C1A", tiger, "1234")
  run.log(450.0, first)->ignore
  run.log(500.0, clap)->ignore
  partial(run.tick(600.0).alerts, [{"messageKey": "global.getUnder", "dueMs": 600.0}])
  run.log(700.0, marker("0057", player))->ignore
  run.log(750.0, late)->ignore
  run.log(800.0, clap)->ignore
  equal(run.tick(900.0).alerts, [])
})

check(
  "byakko-un",
  "counts Highest Stakes within a pair and clears the counter at its original deadline",
  () => {
    let run = driver()
    let stake = Input.cast("9C03", boss, None, None)
    partial(run.log(1000.0, stake).alerts, [{"messageKey": "stackNumber", "values": {"num": 1.0}}])
    partial(run.log(11000.0, stake).alerts, [{"messageKey": "stackNumber", "values": {"num": 2.0}}])
    run.tick(21000.0)->ignore
    partial(run.log(22000.0, stake).alerts, [{"messageKey": "stackNumber", "values": {"num": 1.0}}])
  },
)

check("byakko-un", "recovers before Fell Swoop and warns five seconds before the impact", () => {
  let run = driver()
  run.log(1000.0, Input.action("9C22", boss, None))->ignore
  equal(run.tick(10999.0).alerts, [])
  partial(
    run.tick(11000.0).alerts,
    [
      {
        "messageKey": "global.bigAoe",
        "speechKey": "global.bigAoe",
        "severity": "alert",
        "dueMs": 11000.0,
      },
    ],
  )
})

check("byakko-un", "drops pending tank-swap and Fell Swoop warnings on wipe", () => {
  let run = driver()
  run.log(1000.0, Input.action("9C22", boss, None))->ignore
  run.log(2000.0, Input.cast("9C01", boss, Some(player), None))->ignore
  run.log(5000.0, wipe)->ignore
  equal(run.tick(15000.0).alerts, [])
})
