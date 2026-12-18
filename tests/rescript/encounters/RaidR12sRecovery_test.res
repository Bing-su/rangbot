open EncounterTimelineScenario
let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let player: Input.actor = {id: "10FF0001", name: "Player"}
let action = (id, ~name="Lindwurm", ()) => Input.action(id, {...boss, name}, None)
let cast = id => Input.cast(id, boss, None, None)
let gain = (id, ~count="00", ()) => Input.gain(id, boss, player, Some(count), None)
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let scenarios = [
  {
    "name": "Act 1",
    "anchor": action("BEBD", ()),
    "next": "phagocyte-spotlight-1-occurrence-1",
    "remainingMs": 9200.0,
    "setup": [],
    "follow": action("B49A", ()),
    "delayMs": 0.0,
    "key": "global.dirW",
    "severity": "info",
    "durationMs": 3000.0,
    "en": "W",
    "ko": "서",
  },
  {
    "name": "Act 2",
    "anchor": action("BEBE", ()),
    "next": "phagocyte-spotlight-1-occurrence-2",
    "remainingMs": 9200.0,
    "setup": [],
    "follow": gain("BBC", ()),
    "delayMs": 500.0,
    "key": "fleshOrder",
    "severity": "info",
    "durationMs": 10000.0,
    "en": "1",
    "ko": "1",
  },
  {
    "name": "Act 3",
    "anchor": action("BEBF", ()),
    "next": "untargetable",
    "remainingMs": 3100.0,
    "setup": [gain("DE6", ~count="437", ())],
    "follow": cast("B4A1"),
    "delayMs": 0.0,
    "key": "global.dirW",
    "severity": "info",
    "durationMs": 3000.0,
    "en": "W",
    "ko": "서",
  },
  {
    "name": "Curtain Call",
    "anchor": action("BEC0", ()),
    "next": "phagocyte-spotlight-1-occurrence-3",
    "remainingMs": 4000.0,
    "setup": [gain("129B", ())],
    "follow": action("B49A", ()),
    "delayMs": 0.0,
    "key": "getHitEast",
    "severity": "alert",
    "durationMs": 3000.0,
    "en": "Spread in East Cleave",
    "ko": "동쪽 부채꼴에서 산개",
  },
  {
    "name": "P2 opening",
    "anchor": "Director 21:80000000:80000027:15:02:330A:00",
    "next": "arcadia-aflame-occurrence-1",
    "remainingMs": 15200.0,
    "setup": [],
    "follow": cast("B528"),
    "delayMs": 0.0,
    "key": "global.bigAoe",
    "severity": "alert",
    "durationMs": 3000.0,
    "en": "big AoE!",
    "ko": "강한 전체 공격!",
  },
  {
    "name": "Mutating Cells",
    "anchor": action("B505", ()),
    "next": "blood-mana",
    "remainingMs": 6200.0,
    "setup": [gain("12A1", ())],
    "follow": action("B4FD", ~name="Mana Sphere", ()),
    "delayMs": 200.0,
    "key": "manaShapesalpha",
    "severity": "info",
    "durationMs": 8300.0,
    "en": "Avoid Shape AoEs, Wait by Black Hole",
    "ko": "도형 장판 피하기, 블랙홀 옆에서 대기",
  },
  {
    "name": "Meteor",
    "anchor": action("B4F2", ()),
    "next": "downfall",
    "remainingMs": 6100.0,
    "setup": [],
    "follow": gain("1044", ()),
    "delayMs": 0.0,
    "key": "idyllicFireEarthTowerLater",
    "severity": "info",
    "durationMs": 3000.0,
    "en": "Soak Fire/Earth Meteor (later)",
    "ko": "불/땅 메테오 밟기 (나중에)",
  },
  {
    "name": "Temporal Curtain",
    "anchor": action("B51C", ()),
    "next": "clone-takes-portal",
    "remainingMs": 3100.0,
    "setup": [],
    "follow": cast("B509"),
    "delayMs": 0.0,
    "key": "global.bigAoe",
    "severity": "alert",
    "durationMs": 4700.0,
    "en": "big AoE!",
    "ko": "강한 전체 공격!",
  },
  {
    "name": "Final vision",
    "anchor": action("B51E", ~name="Lindschrat", ()),
    "next": "clone-mana-burst-x2-occurrence-2",
    "remainingMs": 1200.0,
    "setup": [],
    "follow": cast("B509"),
    "delayMs": 0.0,
    "key": "global.bigAoe",
    "severity": "alert",
    "durationMs": 4700.0,
    "en": "big AoE!",
    "ko": "강한 전체 공격!",
  },
]
["en", "ko"]->Array.forEach(language => {
  scenarios->Array.forEach(scenario =>
    checkAsync(
      "r12s-recovery",
      `recovers ${scenario["name"]} in ${language} through subsequent guidance and wipe`,
      async () => {
        let run = createDriver(registration, "r12s-recovery", Some(language), None)
        let localized = line =>
          language == "ko"
            ? line
              ->String.replaceAll("Lindwurm", "린드블룸")
              ->String.replaceAll("Lindschrat", "인간형 분열체")
              ->String.replaceAll("Mana Sphere", "마나 구체")
            : line
        run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "52F"}))->ignore
        run.next(
          Driver.wire({
            "kind": "playerSnapshot",
            "elapsedMs": 0.0,
            "playerId": player.id,
            "playerName": player.name,
            "job": 24.0,
          }),
        )->ignore
        run.log(1000.0, localized(scenario["anchor"]))->ignore
        equal(remaining(run, `/${Driver.text(scenario["next"])}`), Some(scenario["remainingMs"]))
        scenario["setup"]->Array.forEachWithIndex(
          (line, ordinal) => {
            let index = Int.toFloat(ordinal)
            run.log(1100.0 +. index, localized(line))->ignore
          },
        )
        run.log(2000.0, localized(scenario["follow"]))->ignore
        equal(run.session.alerts->Array.length, scenario["delayMs"] == 0.0 ? 1 : 0)
        let delivered =
          scenario["delayMs"] == 0.0 ? run.session : run.tick(2000.0 +. scenario["delayMs"])
        partial(
          delivered.alerts,
          [
            {
              "messageKey": scenario["key"],
              "speechKey": scenario["key"],
              "severity": scenario["severity"],
              "durationMs": scenario["durationMs"],
              "dueMs": 2000.0 +. scenario["delayMs"],
            },
          ],
        )
        let locale = await ContentRuntime.createI18n(language, registration.catalogs)
        equal(
          translatedMessage(
            locale,
            scenario["key"],
            Some({language, values: ?alertValues(delivered.alerts->Array.get(0))}),
          ),
          Some(language == "ko" ? scenario["ko"] : scenario["en"]),
        )
        run.log(3000.0, wipe)->ignore
        equal(run.upcoming(), [])
        let restarted = run.log(4000.0, localized(action("B49A", ())))
        partial(
          restarted.sharedState,
          {
            "phase": "doorboss",
            "hasRot": Null.null,
            "towerAssignment": Null.null,
            "idyllic": {"vision": Null.null},
          },
        )
        partial(restarted.alerts, [{"messageKey": "global.dirW", "dueMs": 4000.0}])
        equal(run.failures, [])
      },
    )
  )
})

[
  {"anchor": action("B51C", ()), "follow": [cast("BBE2"), action("BBE2", ())], "vision": 6.0},
  {"anchor": action("B51E", ~name="Lindschrat", ()), "follow": [action("BE5D", ())], "vision": 8.0},
]->Array.forEach(scenario =>
  check(
    "r12s-recovery",
    `does not reconstruct lost clone assignments at vision ${Driver.text(scenario["vision"])}`,
    () => {
      let run = createDriver(registration, "r12s-missing-assignments", Some("en"), None)
      run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "52F"}))->ignore
      run.next(
        Driver.wire({
          "kind": "playerSnapshot",
          "elapsedMs": 0.0,
          "playerId": player.id,
          "playerName": player.name,
          "job": 24.0,
        }),
      )->ignore
      run.log(1000.0, scenario["anchor"])->ignore
      let followups =
        scenario["follow"]->Array.mapWithIndex(
          (line, index) => run.log(2000.0 +. Int.toFloat(index) *. 100.0, line),
        )
      equal(followups->Array.flatMap(frame => frame.alerts), [])
      partial(
        run.session.sharedState,
        {"idyllic": {"vision": scenario["vision"], "plan": Null.null, "visionEight": Null.null}},
      )
      equal(run.failures, [])
    },
  )
)
