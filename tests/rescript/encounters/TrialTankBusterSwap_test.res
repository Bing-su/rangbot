open EncounterTimelineScenario
let player: Input.actor = {id: "10000001", name: "Player"}
[
  ("dt-trial-zoraal-ja-ex", "4B1", "993E", "Zoraal Ja"),
  ("dt-trial-queen-eternal-ex", "4DB", "A00A", "Queen Eternal"),
  ("dt-trial-shinryu-un", "55C", "C478", "Shinryu"),
]->Array.forEach(((id, zone, abilityId, name)) =>
  checkAsync("tank-buster-swap", `retains the ${id} tank swap without a recipient`, async () => {
    let registration = registration(id)

    let run = createDriver(registration, id, None, None)
    run.next(Driver.wire(Input.zone(1.0, 0.0, zone)))->ignore
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": JobIds.jobIds.pld->Int.toFloat,
      }),
    )->ignore
    let boss: Input.actor = {id: "40000001", name}
    partial(
      run.log(100.0, Input.cast(abilityId, boss, None, None)).alerts,
      [
        {
          "messageKey": "global.tankSwap",
          "speechKey": "global.tankSwap",
          "severity": "alarm",
          "dueMs": 100.0,
        },
      ],
    )
    partial(
      run.log(200.0, Input.cast(abilityId, boss, Some(boss), None)).alerts,
      [{"messageKey": "global.tankSwap", "severity": "alarm", "dueMs": 200.0}],
    )
    partial(
      run.log(300.0, Input.cast(abilityId, boss, Some(player), None)).alerts,
      [{"messageKey": "global.tankBusterOnYou", "severity": "alert", "dueMs": 300.0}],
    )
    let translator = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(
      translatedMessage(translator, "global.tankSwap", Some({language: "en"})),
      Some("Tank Swap!"),
    )
    equal(
      translatedMessage(translator, "global.tankSwap", Some({language: "ko"})),
      Some("탱 교대"),
    )
  })
)
