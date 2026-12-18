open EncounterScenario

module R4n = WickedThunderNormalFixture
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let enter = (run: Driver.driver, zoneId) =>
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": zoneId}))->ignore
let languages = ["en", "ko"]

languages->Array.forEach(language => {
  Vitest.verifyAsync(
    `restores R4N forecast and grouped clone guidance in ${language}`,
    async () => {
      let entry = registration("dt-raid-r4n")
      let run = createDriver(entry, "r4n-recovered", Some(language), None)
      let name = language == "en" ? "Wicked Thunder" : "위키드 선더"
      let boss: Input.actor = {id: "40000001", name}
      enter(run, "4CF")
      run.log(100.0, Input.action("92AD", boss, None))->ignore
      equal(remaining(run, "/fourfold-blast-1218"), Some(20400.0))
      run.log(1000.0, Input.cast("92BC", boss, None, None))->ignore
      run.log(2100.0, R4n.position("40000002", Math.Constants.pi))->ignore
      run.log(2200.0, R4n.cleave("40000002", "left"))->ignore
      equal(run.tick(2700.0).alerts, [])
      run.log(2800.0, R4n.position("40000003", Math.Constants.pi /. 2.0))->ignore
      run.log(2900.0, R4n.cleave("40000003", "right"))->ignore
      partial(
        run.tick(3400.0).alerts,
        [
          {
            "messageKey": "twice",
            "speechKey": "twice",
            "severity": "info",
            "dueMs": 3400.0,
            "durationMs": 7300.0,
            "values": {"dir": "NE"},
          },
        ],
      )
      let locale = await ContentRuntime.createI18n(language, entry.catalogs)
      let values = dict{"dir": ContentRuntime.Text("NE")}
      equal(
        translated(locale, "twice", Some(values)),
        Some(language == "en" ? "NE x2" : "북동 x2"),
      )
      run.log(3500.0, wipe)->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
  Vitest.verify(`keeps the source-empty R7N registration silent in ${language}`, () => {
    let run = createDriver(registration("dt-raid-r7n"), "r7n-empty", Some(language), None)
    enter(run, "4EC")
    run.log(0.0, "260 104:1:0:1:1")->ignore
    run.log(100.0, "260 104:1:1:1:1")->ignore
    run.tick(60000.0)->ignore
    equal(run.upcoming(), [])
    equal(run.alerts, [])
    run.log(60100.0, wipe)->ignore
    equal(run.upcoming(), [])
    equal(run.failures, [])
  })
})

type recovery = {
  id: string,
  zone: string,
  boss: string,
  koreanBoss: string,
  anchor: string,
  row: string,
  probeMs: float,
  remainingMs: float,
  cast: string,
  message: string,
  severity: string,
  durationMs: float,
  en: string,
  ko: string,
}
let cases: array<recovery> = [
  {
    id: "dt-raid-r9n",
    zone: "528",
    boss: "Vamp Fatale",
    koreanBoss: "뱀프 파탈",
    anchor: "B35B",
    row: "middle-551",
    probeMs: 1000.0,
    remainingMs: 5200.0,
    cast: "BEB8",
    message: "rightMax",
    severity: "info",
    durationMs: 3000.0,
    en: "Right max melee => Left max melee",
    ko: "오른쪽 칼끝딜 => 왼쪽 칼끝딜",
  },
  {
    id: "dt-raid-r9n",
    zone: "528",
    boss: "Vamp Fatale",
    koreanBoss: "뱀프 파탈",
    anchor: "B342",
    row: "pulping-pulse-3393",
    probeMs: 1000.0,
    remainingMs: 6000.0,
    cast: "BEBA",
    message: "leftMax",
    severity: "info",
    durationMs: 3000.0,
    en: "Left max melee => Right max melee",
    ko: "왼쪽 칼끝딜 => 오른쪽 칼끝딜",
  },
  {
    id: "dt-raid-r5n",
    zone: "4E8",
    boss: "Dancing Green",
    koreanBoss: "댄싱 그린",
    anchor: "A6FF",
    row: "funky-floor-774",
    probeMs: 1000.0,
    remainingMs: 3100.0,
    cast: "A6C9",
    message: "west",
    severity: "info",
    durationMs: 3000.0,
    en: "West",
    ko: "서쪽",
  },
  {
    id: "dt-raid-r6n",
    zone: "4EA",
    boss: "Sugar Riot",
    koreanBoss: "슈거 라이엇",
    anchor: "A663",
    row: "taste-of-fire-taste-of-thunder-cast-3302",
    probeMs: 1000.0,
    remainingMs: 22100.0,
    cast: "A65B",
    message: "waterStacks",
    severity: "info",
    durationMs: 3000.0,
    en: "Healer Groups (in water)",
    ko: "물에서 힐러 그룹 쉐어",
  },
  {
    id: "dt-raid-r2n",
    zone: "4CB",
    boss: "Honey B. Lovely",
    koreanBoss: "허니 B. 러블리",
    anchor: "917A",
    row: "fracture-971",
    probeMs: 1000.0,
    remainingMs: 9000.0,
    cast: "9173",
    message: "awayFromFront",
    severity: "alert",
    durationMs: 3000.0,
    en: "Away From Front",
    ko: "대상 전방 피하기",
  },
  {
    id: "dt-raid-r3n",
    zone: "4CD",
    boss: "Brute Bomber",
    koreanBoss: "브루트 봄버",
    anchor: "93BE",
    row: "lariat-combo-cast-2037",
    probeMs: 11000.0,
    remainingMs: 28000.0,
    cast: "9ADC",
    message: "eastWest",
    severity: "info",
    durationMs: 15000.0,
    en: "East, then West",
    ko: "동쪽 => 서쪽",
  },
]

cases->Array.forEach(scenario =>
  languages->Array.forEach(language =>
    Vitest.verifyAsync(
      `recovers ${scenario.id} on ${scenario.anchor} and delivers subsequent ${language} guidance without an opening`,
      async () => {
        let entry = registration(scenario.id)
        let run = createDriver(entry, scenario.id, Some(language), None)
        let name = language == "en" ? scenario.boss : scenario.koreanBoss
        let boss: Input.actor = {id: "40000001", name}
        enter(run, scenario.zone)
        equal(run.upcoming(), [])
        run.log(1000.0, Input.action(scenario.anchor, boss, None))->ignore
        run.tick(scenario.probeMs)->ignore
        equal(remaining(run, "/" ++ scenario.row), Some(scenario.remainingMs))
        let dueMs = scenario.probeMs +. 100.0
        let alert =
          run.log(dueMs, Input.cast(scenario.cast, boss, None, None)).alerts
          ->Array.get(0)
          ->Option.getOrThrow(~message="Missing post-recovery guidance for " ++ scenario.id)
        partial(
          alert,
          {
            "messageKey": scenario.message,
            "speechKey": scenario.message,
            "dueMs": dueMs,
            "severity": scenario.severity,
            "durationMs": scenario.durationMs,
          },
        )
        let locale = await ContentRuntime.createI18n(language, entry.catalogs)
        equal(
          translated(locale, alert.messageKey, None),
          Some(language == "en" ? scenario.en : scenario.ko),
        )
        equal(run.failures, [])
        run.log(scenario.probeMs +. 200.0, wipe)->ignore
        equal(run.upcoming(), [])
      },
    )
  )
)
