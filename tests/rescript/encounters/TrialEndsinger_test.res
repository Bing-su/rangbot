open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "The Endsinger"}
let star: Input.actor = {id: "40000002", name: "Doomed Stars"}
let entry = registration("ew-trial-endsinger")
let registration = entry
let setup = () => {
  let driver = createDriver(registration, "endsinger", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3E5", "elapsedMs": 0.0}))->ignore
  driver
}
let tetherToStar = () => {
  `Tether 23:${Driver.text(boss.id)}:${Driver.text(boss.name)}:${Driver.text(
      star.id,
    )}:${Driver.text(star.name)}:0000:0000:00A6:00000000:0000:0000`
}
checkAsync(
  "endsinger",
  "queries the original star after 500 ms and keeps its direction for a later Fatalism",
  async () => {
    let driver = setup()
    driver.log(100.0, Input.cast("662E", star, None, None))->ignore
    equal(driver.tick(599.0).positionRequests, [])
    let request = driver.request(Some(driver.tick(600.0)))
    partial(request, {"actorIds": [star.id]})
    driver.reply(
      650.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: star.id, x: 90.0, y: 90.0, sampledAtMs: 640.0}],
      }),
    )->ignore
    driver.log(20000.0, tetherToStar())->ignore
    driver.tick(29999.0)->ignore
    equal(driver.alerts->Array.length, 1)
    driver.tick(30000.0)->ignore
    equal(driver.failures, [])
    equal(
      driver.alerts->Array.map(({messageKey, dueMs}) => (messageKey, dueMs)),
      [("global.direction.SE", 650.0), ("global.direction.SE", 30000.0)],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    let alert = at(driver.alerts, 0)
    equal(translatedMessage(i18n, alert.messageKey, Some({language: "en"})), Some("Southeast"))
    equal(
      translatedMessage(i18n, alert.speechKey->Option.getOr(""), Some({language: "ko"})),
      Some("남동쪽"),
    )
  },
)

check("endsinger", "drops a pending Interstellar when the encounter reaches Planetes", () => {
  let driver = setup()
  driver.log(100.0, Input.cast("662C", boss, None, None))->ignore
  driver.log(1000.0, Input.nameToggle(boss, "00"))->ignore
  driver.log(2000.0, Input.cast("6B58", boss, None, None))->ignore
  equal(driver.tick(5000.0).positionRequests, [])
  equal(driver.alerts->Array.map(({messageKey}) => messageKey), ["global.aoe"])
})
