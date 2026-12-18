open EncounterTimelineScenario
let registration = registration("dt-alliance-windurst-third-walk")
let scenarios = [
  {
    "name": "Shockwave",
    "source": "Shantotto the Demon",
    "koSource": "악마 샨토토",
    "anchor": "C40B",
    "cast": false,
    "next": "falling-rubble-11671",
    "remainingMs": 7900.0,
    "follow": "C41E",
    "followSource": "Shantotto the Demon",
    "koFollowSource": "악마 샨토토",
    "delayMs": 0.0,
    "key": "awayFront",
    "severity": "alert",
    "en": "Avoid Front",
    "ko": "앞쪽 피하기",
  },
  {
    "name": "Perfect Defense",
    "source": "Alexander Resurrected",
    "koSource": "부활한 알렉산더",
    "anchor": "C3E5",
    "cast": true,
    "next": "karmic-shielding-21586",
    "remainingMs": 16000.0,
    "follow": "C5FE",
    "followSource": "Gordius System",
    "koFollowSource": "고르디우스 시스템",
    "delayMs": 0.0,
    "key": "alexander-karmic-shielding",
    "severity": "alarm",
    "en": "Attack only unshielded Gordius",
    "ko": "보호막 없는 시스템만 공격",
  },
  {
    "name": "Divine Judgment",
    "source": "Alexander Resurrected",
    "koSource": "부활한 알렉산더",
    "anchor": "C3E9",
    "cast": false,
    "next": "middle-22135",
    "remainingMs": 13200.0,
    "follow": "C3DF",
    "followSource": "Alexander Resurrected",
    "koFollowSource": "부활한 알렉산더",
    "delayMs": 500.0,
    "key": "avoidSpears",
    "severity": "info",
    "en": "Avoid spear triangles",
    "ko": "회전하는 부채꼴 피하기",
  },
  {
    "name": "intermission tether",
    "source": "Promathia",
    "koSource": "프로마시아",
    "anchor": "C4A9",
    "cast": false,
    "next": "false-genesis-31238",
    "remainingMs": 8600.0,
    "follow": "C48D",
    "followSource": "Promathia",
    "koFollowSource": "프로마시아",
    "delayMs": 0.0,
    "key": "global.aoe",
    "severity": "info",
    "en": "AoE",
    "ko": "전체 공격",
  },
  {
    "name": "Deadly Rebirth",
    "source": "Promathia",
    "koSource": "프로마시아",
    "anchor": "C4AB",
    "cast": false,
    "next": "middle-33206",
    "remainingMs": 8200.0,
    "follow": "C490",
    "followSource": "Promathia",
    "koFollowSource": "프로마시아",
    "delayMs": 500.0,
    "key": "avoidExplosions",
    "severity": "info",
    "en": "Avoid Puddle Explosions",
    "ko": "장판 폭발 피하기",
  },
  {
    "name": "Celestial Trail",
    "source": "Hollow King",
    "koSource": "공허의 왕",
    "anchor": "BFF3",
    "cast": false,
    "next": "celestial-trail-1-towers-42379",
    "remainingMs": 26700.0,
    "follow": "C000",
    "followSource": "Hollow King",
    "koFollowSource": "공허의 왕",
    "delayMs": 0.0,
    "key": "northwest",
    "severity": "info",
    "en": "Northwest",
    "ko": "북서쪽",
  },
]
["en", "ko"]->Array.forEach(language => {
  scenarios->Array.forEach(scenario =>
    checkAsync(
      "windurst-third-walk-recovery",
      `recovers at ${scenario["name"]} (${language}) through subsequent guidance and wipe`,
      async () => {
        let run = createDriver(registration, "windurst-recovery", Some(language), None)
        run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "558"}))->ignore
        let anchorSource: Input.actor = {
          id: "40000001",
          name: language == "ko" ? scenario["koSource"] : scenario["source"],
        }
        run.log(
          1000.0,
          scenario["cast"]
            ? Input.cast(scenario["anchor"], anchorSource, None, None)
            : Input.action(scenario["anchor"], anchorSource, None),
        )->ignore
        equal(remaining(run, `/${Driver.text(scenario["next"])}`), Some(scenario["remainingMs"]))
        run.log(
          2000.0,
          Input.cast(
            scenario["follow"],
            {
              id: "40000002",
              name: language == "ko" ? scenario["koFollowSource"] : scenario["followSource"],
            },
            None,
            None,
          ),
        )->ignore
        let immediate = run.session
        run.tick(2000.0 +. max(0.0, scenario["delayMs"] -. 1.0))->ignore
        equal(run.session.alerts, [])
        let delivered =
          scenario["delayMs"] == 0.0 ? immediate : run.tick(2000.0 +. scenario["delayMs"])
        partial(
          delivered.alerts,
          [
            {
              "messageKey": scenario["key"],
              "speechKey": scenario["key"],
              "severity": scenario["severity"],
              "dueMs": 2000.0 +. scenario["delayMs"],
              "durationMs": 3000.0,
            },
          ],
        )
        let locale = await ContentRuntime.createI18n(language, registration.catalogs)
        equal(
          translatedMessage(locale, scenario["key"], Some({language: language})),
          Some(language == "ko" ? scenario["ko"] : scenario["en"]),
        )
        run.log(3000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
        equal(run.upcoming(), [])
        equal(run.failures, [])
      },
    )
  )
})
