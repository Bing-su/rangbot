open EncounterTimelineScenario
checkAsync(
  "zodiark",
  "calls Ania on the target and distinguishes both Algedon directions",
  async () => {
    let registered = registration("ew-trial-zodiark")

    let driver = createDriver(registered, "zodiark", Some("ko"), None)
    let boss: Input.actor = {id: "40000001", name: "조디아크"}
    let player: Input.actor = {id: "10000001", name: "Player"}
    driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3E0", "elapsedMs": 0.0}))->ignore
    driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    driver.log(100.0, Input.cast("6B62", boss, Some(player), None))->ignore
    driver.log(200.0, Input.cast("67D1", boss, None, None))->ignore
    driver.log(300.0, Input.cast("67D2", {...boss, name: "Other Boss"}, None, None))->ignore
    driver.log(400.0, Input.cast("67D2", boss, None, None))->ignore
    equal(driver.failures, [])
    equal(
      driver.alerts->Array.map(({messageKey, dueMs}) => (messageKey, dueMs)),
      [("global.tankBusterOnYou", 100.0), ("algedonNe", 200.0), ("algedonNw", 400.0)],
    )
    let translator = await ContentRuntime.createI18n("en", registered.catalogs)
    [
      (at(driver.alerts, 1), "Go NE (knockback)", "북동쪽으로 (넉백)"),
      (at(driver.alerts, 2), "Go NW (knockback)", "북서쪽으로 (넉백)"),
    ]->Array.forEach(((alert, en, ko)) => {
      [Some(alert.messageKey), alert.speechKey]->Array.forEach(
        key => {
          equal(
            translatedMessage(translator, key->Option.getOr(""), Some({language: "en"})),
            Some(en),
          )
          equal(
            translatedMessage(translator, key->Option.getOr(""), Some({language: "ko"})),
            Some(ko),
          )
        },
      )
    })
  },
)
