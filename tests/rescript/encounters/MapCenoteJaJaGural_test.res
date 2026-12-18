open FieldContentScenario
type localizedBoss = {language: string, name: string, spawnText: string}
let entry = registration("dt-map-cenote-ja-ja-gural")
let registration = entry
let player: Input.actor = {id: "10000001", name: "Player"}
(
  [
    {language: "en", name: "Golden Molter", spawnText: "Fortune spawned!"},
    {language: "ko", name: "황금 허물", spawnText: "Fortune 등장!"},
  ]: array<localizedBoss>
)->Array.forEach(({language, name, spawnText}) =>
  checkAsync(
    "cenote-ja-ja-gural",
    `warns before combat and filters the personal cast in ${Driver.text(language)}`,
    async () => {
      let run = createDriver(registration, "cenote", Some(language), None)
      run.next(Driver.wire(Input.zone(1.0, 0.0, "4B9")))->ignore
      run.next(
        Driver.wire({
          "kind": "playerSnapshot",
          "elapsedMs": 0.0,
          "playerId": player.id,
          "playerName": player.name,
          "job": 19.0,
        }),
      )->ignore
      let spawn = (at, actorId, nameId) =>
        run.log(
          at,
          `AddCombatant 03:${actorId}:Fortune:00:64:0000:00::${Driver.text(
              nameId,
            )}:1:100:100:0:0:0:0:0:0:0:0`,
        ).alerts
      let first = spawn(100.0, "40000001", 13240.0)
      partial(first, [{"messageKey": "fortuneSpawn", "dueMs": 100.0, "severity": "info"}])
      equal(spawn(200.0, "40000002", 13240.0), [])
      partial(spawn(300.0, "40000003", 13241.0), [{"messageKey": "fortuneSpawn"}])
      equal(
        [spawn(400.0, "40000004", 13242.0), spawn(500.0, "40000005", 13243.0)]->Array.map(
          alerts => alerts->Array.map(({messageKey}) => messageKey),
        ),
        [["troupesSpawn"], []],
      )
      partial(spawn(1100.0, "40000006", 13240.0), [{"messageKey": "fortuneSpawn"}])
      let boss: Input.actor = {id: "40000007", name}
      equal(
        run.log(
          1200.0,
          Input.cast("96B4", boss, Some({id: "10000002", name: "Other"}), None),
        ).alerts,
        [],
      )
      partial(
        run.log(1300.0, Input.cast("96B4", boss, Some(player), None)).alerts,
        [{"messageKey": "global.spread", "dueMs": 1300.0}],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(i18n, "fortuneSpawn", Some({values: ?alertValues(first->Array.get(0))})),
        Some(spawnText),
      )
    },
  )
)
