open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Phoinix"}
let entry = registration("ew-raid-p3n")
let registration = entry
let enter = () => {
  let driver = createDriver(registration, "p3n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3EE", "elapsedMs": 0.0}))->ignore
  driver
}
let ash = heading => {
  `20|2026-11-27T00:00:00.0000000+00:00|40000002|Sparkfledged|66AB|Ashen Eye|E0000000||5.000|100|100|0|${heading}|0123456789abcdef`
}
checkAsync(
  "p3n",
  "announces the opposite of the second heading, then the first heading, once per Fledgling Flight",
  async () => {
    let driver = enter()
    let flight = Input.action("66AA", boss, Some({targetIndex: 0.0, targetCount: 2.0}))
    equal(driver.log(100.0, ash("0")).alerts, [])
    driver.log(1000.0, flight)->ignore
    equal(driver.log(10200.0, ash("3.14159")).alerts, [])
    let {alerts} = driver.log(12100.0, ash("1.5708"))
    partial(
      alerts,
      [
        {
          "messageKey": "ashenEye",
          "speechKey": "ashenEye",
          "values": {"first": "W", "second": "N"},
          "dueMs": 12100.0,
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    let values = dict{"first": ContentRuntime.Text("W"), "second": ContentRuntime.Text("N")}
    equal(
      translatedMessage(i18n, "ashenEye", Some({language: "en", values})),
      Some("West => North"),
    )
    equal(
      translatedMessage(i18n, "ashenEye", Some({language: "ko", values})),
      Some("서쪽 => 북쪽"),
    )
    equal(driver.log(14100.0, ash("0")).alerts, [])
    equal(driver.log(16100.0, ash("-1.5708")).alerts, [])
    driver.log(60000.0, Input.action("66AA", boss, None))->ignore
    driver.log(68900.0, ash("0"))->ignore
    partial(
      driver.log(70800.0, ash("-1.5708")).alerts,
      [{"messageKey": "ashenEye", "values": {"first": "E", "second": "S"}}],
    )
  },
)

[1.0, 2.0]->Array.forEach(missing =>
  check("p3n", `withholds directions if Ashen Eye ${Driver.text(missing)} is missing`, () => {
    let driver = enter()
    driver.log(239600.0, Input.action("66AA", boss, None))->ignore
    if missing != 1.0 {
      driver.log(248800.0, ash("3.14159"))->ignore
    }
    if missing != 2.0 {
      driver.log(250700.0, ash("1.5708"))->ignore
    }
    driver.log(252700.0, ash("0"))->ignore
    driver.log(254700.0, ash("-1.5708"))->ignore
    equal(driver.alerts, [])
  })
)

check(
  "p3n",
  "withholds directional advice for a missing heading and clears incomplete evidence on wipe",
  () => {
    let driver = enter()
    let flight = Input.action("66AA", boss, None)
    driver.log(1000.0, flight)->ignore
    driver.log(10200.0, ash(""))->ignore
    let missing = driver.log(12100.0, ash("0"))
    equal(missing.alerts, [])
    contains(missing.ruleTrace, someObject({"reason": "insufficientEvidence"}))
    driver.log(20000.0, Input.action("66AA", boss, None))->ignore
    driver.log(29200.0, ash("0"))->ignore
    driver.log(30000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
    equal(driver.log(31100.0, ash("0")).alerts, [])
  },
)

check("p3n", "a late first flight target cannot restart Ashen Eye collection", () => {
  let driver = enter()
  let hit = index =>
    Input.action("66AA", boss, Some({actionSequence: "AB", targetIndex: index, targetCount: 2.0}))
  driver.log(1000.0, hit(1.0))->ignore
  driver.log(10200.0, ash("3.14159"))->ignore
  driver.log(11000.0, hit(0.0))->ignore
  partial(
    driver.log(12100.0, ash("1.5708")).alerts,
    [{"messageKey": "ashenEye", "values": {"first": "W", "second": "N"}}],
  )
})
