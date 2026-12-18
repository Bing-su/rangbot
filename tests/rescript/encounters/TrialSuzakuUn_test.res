open EncounterTimelineScenario
type localeCase = {language: string, name: string, raidwide: string, behind: string}
let entry = registration("dt-trial-suzaku-un")
let registration = entry
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let marker = (id, target: Input.actor) => {
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
}
(
  [
    {language: "en", name: "Suzaku", raidwide: "AoE", behind: "Get Behind"},
    {language: "ko", name: "주작", raidwide: "전체 공격", behind: "뒤로 이동"},
  ]: array<localeCase>
)->Array.forEach(({language, name, raidwide, behind}) =>
  checkAsync(
    "suzaku-un",
    `preserves Suzaku's cast, action and marker callouts in ${Driver.text(language)}`,
    async () => {
      let run = createDriver(registration, "suzaku-un", Some(language), None)
      let boss: Input.actor = {id: "40000001", name}
      run.next(Driver.wire(Input.zone(1.0, 0.0, "4F8")))->ignore
      run.next(
        Driver.wire({
          "kind": "playerSnapshot",
          "elapsedMs": 0.0,
          "playerId": player.id,
          "playerName": player.name,
          "job": 19.0,
        }),
      )->ignore
      run.log(20.0, Input.action("A801", boss, None))->ignore
      equal(run.log(30.0, marker("008B", other)).alerts, [])
      equal(run.log(40.0, Input.cast("A802", {...boss, name: "Other"}, None, None)).alerts, [])
      let warnings = [
        (Input.cast("A7FC", boss, None, None), "aoe", "info"),
        (marker("008B", player), "spread", "info"),
        (Input.cast("A7FB", boss, Some(player), None), "tankBusterOnYou", "alert"),
        (Input.cast("A807", boss, None, None), "aoe", "info"),
        (Input.cast("A804", boss, Some(boss), None), "tankBuster", "alert"),
        (Input.action("A804", boss, None), "getBehind", "alert"),
        (marker("00A1", other), "stackOnPlayer", "alert"),
        (Input.cast("A802", boss, None, None), "getOut", "alert"),
        (Input.cast("A803", boss, None, None), "getIn", "alert"),
      ]
      warnings->Array.forEachWithIndex(
        ((line, key, severity), ordinal) => {
          let index = Int.toFloat(ordinal)
          let dueMs = 100.0 +. index *. 100.0
          partial(
            run.log(dueMs, line).alerts,
            [
              {
                "dueMs": dueMs,
                "durationMs": 3000.0,
                "messageKey": "global." ++ Driver.text(key),
                "severity": severity,
                "speechKey": "global." ++ Driver.text(key),
              },
            ],
          )
        },
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, "global.aoe", None), Some(raidwide))
      equal(translated(i18n, "global.getBehind", None), Some(behind))
    },
  )
)
