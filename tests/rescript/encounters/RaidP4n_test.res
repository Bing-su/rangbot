open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Hesperos"}
let entry = registration("ew-raid-p4n")
let registration = entry
let enter = () => {
  let driver = createDriver(registration, "p4n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3F0", "elapsedMs": 0.0}))->ignore
  driver
}
[
  ("6A4A", 0.0, "Go North Edge", "북쪽 구석으로"),
  ("6A4C", 0.0, "Go East Edge", "동쪽 구석으로"),
  ("6A4B", 0.0, "Go South Edge", "남쪽 구석으로"),
  ("6A4D", 0.0, "Go West Edge", "서쪽 구석으로"),
  ("6DAE", 2000.0, "North Knockback", "북쪽 넉백"),
  ("6DB0", 2000.0, "East Knockback", "동쪽 넉백"),
  ("6DAF", 2000.0, "South Knockback", "남쪽 넉백"),
  ("6DB1", 2000.0, "West Knockback", "서쪽 넉백"),
]->Array.forEach(((id, delay, en, ko)) =>
  checkAsync("p4n", `renders Shift ${id} at the matching side and time`, async () => {
    let driver = enter()
    let cast = driver.log(100.0, Input.cast(id, boss, None, None))
    let beforeDue = delay == 0.0 ? [] : driver.tick(100.0 +. delay -. 1.0).alerts
    equal(beforeDue, [])
    equal(cast.alerts->Array.map(({dueMs}) => dueMs), delay == 0.0 ? [100.0] : [])
    if delay > 0.0 {
      driver.tick(100.0 +. delay)->ignore
    }
    let alert = EncounterScenario.at(driver.alerts, 0)
    equal(driver.alerts->Array.length, 1)
    equal(Some(alert.SessionFrame.dueMs), Some(100.0 +. delay))
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    [("en", en), ("ko", ko)]->Array.forEach(
      ((language, text)) => {
        [Some(alert.messageKey), alert.speechKey]->Array.forEach(
          key => {
            equal(key->Option.isSome, true)
            equal(
              translatedMessage(i18n, key->Option.getOr(""), Some({language: language})),
              Some(text),
            )
          },
        )
      },
    )
  })
)

check("p4n", "delays Well Pinax by four seconds and clears pending knockback after a wipe", () => {
  let driver = enter()
  driver.log(100.0, Input.cast("6A3E", boss, None, None))->ignore
  equal(driver.tick(4099.0).alerts, [])
  partial(driver.tick(4100.0).alerts, [{"messageKey": "middleKnockback", "dueMs": 4100.0}])
  driver.log(5000.0, Input.cast("6A3E", boss, None, None))->ignore
  driver.log(6000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(driver.tick(9000.0).alerts, [])
})
