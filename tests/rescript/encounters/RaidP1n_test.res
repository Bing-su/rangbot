open EncounterTimelineScenario
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other Player"}
let boss: Input.actor = {id: "40000001", name: "Erichthonios"}
let setup = (~language="en", ()) => {
  let registered = registration("ew-raid-p1n")

  let driver = createDriver(registered, "p1n", Some(language), None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3EA", "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  ({driver, catalogs: registered.catalogs}: EncounterTimelineScenario.setup)
}
[
  ("en", "6DA2", "Erichthonios", Some("global.goLeft")),
  ("ko", "6DA3", "에리크토니오스", Some("global.goRight")),
  ("en", "65F4", "Erichthonios", Some("global.aoe")),
  ("en", "65E9", "Erichthonios", Some("global.aoe")),
  ("en", "65EA", "Erichthonios", Some("global.aoe")),
  ("en", "6DA2", "Other Boss", None),
]->Array.forEach(((language, id, name, expected)) =>
  check("p1n", `routes ${language} cast ${id} from ${name}`, () => {
    let {driver} = setup(~language, ())
    driver.log(100.0, Input.cast(id, {...boss, name}, None, None))->ignore
    equal(
      driver.alerts->Array.map(({messageKey}) => messageKey),
      expected->Option.mapOr([], key => [key]),
    )
  })
)

[
  ("0001", player, Some("global.knockback")),
  ("0001", other, None),
  ("003E", other, Some("global.stackMarker")),
]->Array.forEach(((marker, target, expected)) =>
  check("p1n", `handles marker ${marker} on ${target.name}`, () => {
    let {driver} = setup()
    driver.log(
      100.0,
      `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
          target.name,
        )}:0000:0000:${marker}:0000:0000:0000`,
    )->ignore
    equal(
      driver.alerts->Array.map(({messageKey}) => messageKey),
      expected->Option.mapOr([], key => [key]),
    )
  })
)

[
  ("19", Some("global.tankBusterOnPlayer")),
  ("24", Some("global.tankBusterOnPlayer")),
  ("34", Some("global.tankBusterOnPlayer")),
  ("36", Some("global.tankBusterOnPlayer")),
  ("25", None),
]->Array.forEach(((job, expected)) =>
  check("p1n", `applies Heavy Hand's mitigation role filter for job ${job}`, () => {
    let {driver} = setup()
    driver.log(
      10.0,
      `PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6`,
    )->ignore
    driver.log(100.0, Input.cast("65F3", boss, Some(other), None))->ignore
    equal(
      driver.alerts->Array.map(({messageKey}) => messageKey),
      expected->Option.mapOr([], key => [key]),
    )
  })
)

[
  ("AB3", "00", player, "Get hit by red", "빨간색 맞기"),
  ("AB4", "00", player, "Get hit by blue", "파란색 맞기"),
  ("893", "14C", other, "Stand on light", "흰색 바닥 위에 서기"),
  ("893", "14B", other, "Stand on fire", "빨간색 바닥 위에 서기"),
]->Array.forEach(((effect, count, target, en, ko)) =>
  checkAsync("p1n", `renders status ${effect} count ${count} in both languages`, async () => {
    let {driver, catalogs} = setup()
    driver.log(100.0, Input.gain(effect, boss, target, Some(count), None))->ignore
    equal(driver.failures, [])
    equal(driver.alerts->Array.length, 1)
    let alert = EncounterScenario.at(driver.alerts, 0)
    partial(alert, {"dueMs": 100.0, "severity": "alert"})
    let i18n = await ContentRuntime.createI18n("en", catalogs)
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

check("p1n", "does not call Intemperance colors for another player", () => {
  let {driver} = setup()
  driver.log(100.0, Input.gain("AB3", boss, other, None, None))->ignore
  equal(driver.alerts, [])
})
