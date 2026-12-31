open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Hydaelyn"}
let player: Input.actor = {id: "10000001", name: "Player"}
let setup = () => {
  let registered = registration("ew-trial-hydaelyn")

  let driver = createDriver(registered, "hydaelyn", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3E3", "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  {driver, catalogs: registered.catalogs}
}
checkAsync(
  "hydaelyn",
  "uses the delayed holy marker, consumes Crystallize, and renders both languages",
  async () => {
    let {driver, catalogs} = setup()
    driver.log(
      100.0,
      Input.action("659C", boss, Some({targetIndex: 1.0, targetCount: 8.0})),
    )->ignore
    driver.log(
      150.0,
      Input.action("659C", boss, Some({targetIndex: 2.0, targetCount: 8.0})),
    )->ignore
    driver.log(1000.0, Input.cast("6C0C", boss, None, None))->ignore
    driver.log(4200.0, Input.gain("8E1", boss, player, Some("1B5"), None))->ignore
    driver.tick(6699.0)->ignore
    equal(driver.alerts->Array.map(({messageKey}) => messageKey), ["crystallize"])
    driver.tick(6700.0)->ignore
    driver.tick(8400.0)->ignore
    driver.log(10000.0, Input.cast("6C0C", boss, None, None))->ignore
    driver.tick(17400.0)->ignore
    equal(driver.failures, [])
    equal(
      driver.alerts->Array.map(({messageKey, dueMs}) => (messageKey, dueMs)),
      [("crystallize", 100.0), ("mantle", 6700.0), ("checkMantle", 17400.0)],
    )
    let alerts = driver.alerts
    let crystal = at(alerts, 0)
    let mantle = at(alerts, 1)
    partial(mantle, {"dueMs": 6700.0, "durationMs": 6500.0})
    let i18n = await ContentRuntime.createI18n("en", catalogs)
    [
      (
        Some(crystal.messageKey),
        renderValues(crystal),
        "Crystallize: Spread",
        "크리스탈화: 산개",
      ),
      (crystal.speechKey, renderValues(crystal), "Crystallize: Spread", "크리스탈화: 산개"),
      (Some(mantle.messageKey), renderValues(mantle), "In => Spread", "안으로 => 산개"),
      (mantle.speechKey, renderValues(mantle), "In then Spread", "안으로 그리고 산개"),
    ]->Array.forEach(((key, values, en, ko)) => {
      let key = key->Option.getOrThrow(~message="Missing Crystallize callout")
      equal(translatedMessage(i18n, key, Some({language: "en", ?values})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko", ?values})), Some(ko))
    })
  },
)

check(
  "hydaelyn",
  "keeps the first Mantle neutral without its marker and still warns for observed Crystallize",
  () => {
    let {driver} = setup()
    driver.log(10.0, "260 104:0:1:0:1")->ignore
    driver.log(25100.0, Input.cast("6C0C", boss, None, None))->ignore
    partial(driver.tick(32500.0).alerts, [{"messageKey": "checkMantle"}])
    driver.log(36200.0, Input.action("65C8", boss, None))->ignore
    driver.log(45000.0, Input.action("659E", boss, None))->ignore
    driver.log(54000.0, Input.cast("6C0C", boss, None, None))->ignore
    partial(
      driver.tick(61400.0).alerts,
      [{"messageKey": "mantle", "values": {"position": "check", "crystal": "partyStack"}}],
    )
  },
)

check("hydaelyn", "cancels the delayed Exodus raidwide at a wipe", () => {
  let {driver} = setup()
  driver.log(100.0, Input.action("65BB", boss, None))->ignore
  driver.log(1000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  driver.tick(5100.0)->ignore
  equal(driver.alerts, [])
})

check("hydaelyn", "late Exodus rows cannot schedule a second raidwide", () => {
  let {driver} = setup()
  let (first, second) = Input.twoTargetRows("65BB", boss, "89")
  driver.log(100.0, second)->ignore
  equal(driver.tick(5100.0).alerts->Array.length, 1)
  driver.log(5200.0, first)->ignore
  equal(driver.tick(10200.0).alerts, [])
})

check("hydaelyn", "keeps a later mantle fallback while a marker consumes the crystal", () => {
  let {driver} = setup()
  driver.log(100.0, Input.action("659C", boss, None))->ignore
  driver.log(200.0, Input.cast("6C0C", boss, None, None))->ignore
  driver.log(300.0, Input.gain("8E1", boss, player, Some("1B4"), None))->ignore
  driver.log(400.0, Input.gain("8E1", boss, player, Some("1B5"), None))->ignore
  driver.log(500.0, Input.cast("6C0C", boss, None, None))->ignore
  equal(driver.tick(2800.0).alerts, [])
  partial(
    driver.tick(2900.0).alerts,
    [{"messageKey": "mantle", "values": {"position": "getIn", "crystal": "spread"}}],
  )
  equal(driver.tick(7600.0).alerts, [])
  partial(driver.tick(7900.0).alerts, [{"messageKey": "checkMantle"}])
  equal(driver.failures, [])
})
