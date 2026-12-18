open EndwalkerDungeonScenario
let boss: Input.actor = {id: "40000001", name: "Minduruva"}
type setup = {driver: Driver.driver, catalogs: ContentCatalog.catalogs}
let setup = (~sealArena=true, ()) => {
  let entry = registration("ew-dungeon-the-tower-of-zot")

  let driver = createDriver(entry, "zot", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3B8", "elapsedMs": 0.0}))->ignore
  if sealArena {
    driver.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:E95:F")->ignore
  }
  ({driver, catalogs: entry.catalogs}: setup)
}
[
  ("629A", "6292", "fireOrb", "Under Orb 2", "2번 구슬 밑으로"),
  ("631D", "6293", "bioOrb", "Behind Orb 2", "2번 구슬 뒤로"),
  (
    "631D",
    "6291",
    "fireThenBio",
    "Get Under => Behind Orb 2",
    "보스 아래로 => 2번 구슬 뒤로",
  ),
  (
    "629A",
    "6294",
    "bioThenFire",
    "Get Behind => Under Orb 2",
    "보스 뒤로 => 2번 구슬 밑으로",
  ),
]->Array.forEach(((transmute, cast, key, en, ko)) =>
  checkAsync(
    "the-tower-of-zot",
    `counts an earlier transmute before ${transmute} and translates the ${cast} call`,
    async () => {
      let {driver, catalogs} = setup()
      driver.log(2000.0, Input.cast("631B", boss, None, None))->ignore
      driver.log(3000.0, Input.cast(transmute, boss, None, None))->ignore
      let {alerts} = driver.log(4000.0, Input.cast(cast, boss, None, None))
      partial(
        alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "dueMs": 4000.0,
            "durationMs": 12000.0,
            "values": {"num": 2.0},
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n("en", catalogs)
      equal(
        translatedMessage(
          i18n,
          key,
          Some({language: "en", values: dict{"num": ContentRuntime.Number(2.0)}}),
        ),
        Some(en),
      )
      equal(
        translatedMessage(
          i18n,
          key,
          Some({language: "ko", values: dict{"num": ContentRuntime.Number(2.0)}}),
        ),
        Some(ko),
      )
    },
  )
)

check("the-tower-of-zot", "clears orb state on Dhrupad and on arena release", () => {
  let {driver} = setup()
  driver.log(2000.0, Input.cast("631D", boss, None, None))->ignore
  driver.log(3000.0, Input.cast("629C", boss, None, None))->ignore
  equal(driver.log(4000.0, Input.cast("6292", boss, None, None)).alerts, [])
  driver.log(5000.0, Input.cast("629A", boss, None, None))->ignore
  partial(
    driver.log(6000.0, Input.cast("6292", boss, None, None)).alerts,
    [{"messageKey": "fireOrb", "values": {"num": 1.0}}],
  )
  driver.log(7000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
  driver.log(8000.0, "SystemLogMessage 29:80000001:7DC:0:E95:F")->ignore
  partial(
    driver.log(9000.0, Input.cast("6294", boss, None, None)).alerts,
    [{"messageKey": "global.getBehind"}],
  )
})

check(
  "the-tower-of-zot",
  "starts the Sisters' timeline at Cinduruva's opening ability when the seal was missed",
  () => {
    let {driver} = setup(~sealArena=false, ())
    let sameArena = driver.log(2000.0, Input.action("62A6", {...boss, name: "Sanduruva"}, None))
    equal(running(sameArena), Some(false))
    let recovered = driver.log(3000.0, Input.action("62BA", {...boss, name: "Cinduruva"}, None))
    equal(observedPhase(recovered), Some("magus-sisters/opening"))
    contains(
      driver.upcoming(),
      someObject({"id": "magus-sisters/opening/samsara-20098", "remainingMs": 7300.0}),
    )
  },
)
