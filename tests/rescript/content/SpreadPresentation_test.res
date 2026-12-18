open EncounterScenario
let boss = LightHeavyweightFixture.boss
let marker = id => `TargetIcon 1B:10FF0001:Player:0000:0000:${id}:0000:0000:0000`
let cast = (id, name) => Input.cast(id, boss(name), None, None)

// The shared spread response uses info. R6S Lightning Storm explicitly requests alert.
[
  ("r1s", "4CA", marker("0178"), "info"),
  ("r2n", "4CB", cast("917A", "Honey B. Lovely"), "info"),
  ("r4n", "4CF", marker("0159"), "info"),
  ("r5n", "4E8", cast("A702", "Dancing Green"), "info"),
  ("r5n", "4E8", cast("A703", "Dancing Green"), "info"),
  ("r6n", "4EA", cast("A675", "Sugar Riot"), "info"),
  ("r6s", "4EB", marker("025A"), "alert"),
  ("r8n", "4EE", marker("0178"), "info"),
  ("r12s", "52F", cast("B529", "Lindwurm"), "info"),
  ("jeuno-first-walk", "4E0", marker("00D7"), "info"),
  ("jeuno-first-walk", "4E0", marker("01F3"), "info"),
  ("jeuno-first-walk", "4E0", marker("0137"), "info"),
]->Array.forEach(((name, zoneId, line, severity)) =>
  Vitest.verify(`preserves ${name} spread presentation for ${zoneId}: ${line}`, () => {
    let id = (name == "jeuno-first-walk" ? "dt-alliance-" : "dt-raid-") ++ name
    let run = createDriver(registration(id), "spread-presentation", None, None)
    run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": zoneId}))->ignore
    run.log(0.0, "ChangePrimaryPlayer 02:10FF0001:Player")->ignore
    partial(
      run.log(1000.0, line).alerts,
      [
        {
          "messageKey": "global.spread",
          "speechKey": "global.spread",
          "severity": severity,
          "durationMs": 3000.0,
          "dueMs": 1000.0,
        },
      ],
    )
    equal(run.failures, [])
  })
)
