open EncounterScenario

let registration = registration("dt-dungeon-skydeep-cenote")
let enter = language => start(registration, "skydeep-cenote", "4AA", language)
let verify = (title, run) => check("skydeep-cenote", title, run)
let verifyAsync = (title, run) => checkAsync("skydeep-cenote", title, run)

let maulskull: Input.actor = {id: "40000001", name: "Maulskull"}
let position = (id, x, y) => `271 10F:${id}:0:00:00:${Float.toString(x)}:${Float.toString(y)}:0`
[
  ("13A7", "feather-ray", "troublesome-tail-10191", 4100.0),
  ("13A8", "firearms", "mirror-maneuver-20233", 8300.0),
  ("13A9", "maulskull", "stonecarver-second-30167", 1700.0),
]->Array.forEach(((seal, arena, event, remainingMs)) =>
  verify(`recovers arena ${seal} at its seal and stops on unseal`, () => {
    let run = enter(None)
    let recovered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(recovered), Some(arena ++ "/arena"))
    equal(remaining(run, "/" ++ event), Some(remainingMs))
    run.log(17000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.upcoming(), [])
  })
)

[
  ("en", "Feather Ray", "8F80", -117.0, -109.0, "Safe: NW (on hitbox)"),
  ("ko", "둥글날개", "8F81", -101.0, -93.0, "안전: 북서 (히트박스 안)"),
]->Array.forEach(((language, name, id, west, east, expected)) =>
  verifyAsync(
    `finds the unique free cell after the ${language} shift and consumes the observations`,
    async () => {
      let run = enter(Some(language))
      let boss: Input.actor = {id: "40000001", name}
      let current = Input.cast(id, boss, None, None)
      run.log(1000.0, position("40000002", west, -164.0))->ignore
      let bubble = index =>
        Input.action(
          "8F7F",
          boss,
          Some({actionSequence: "BA", targetIndex: index, targetCount: 2.0}),
        )
      run.log(2000.0, bubble(1.0))->ignore
      run.log(2010.0, position("40000003", east, -164.0))->ignore
      run.log(2020.0, position("40000004", west, -156.0))->ignore
      run.log(2025.0, bubble(0.0))->ignore
      run.log(2030.0, position("40000005", east, -156.0))->ignore
      run.log(2040.0, position("40000005", east, -156.0))->ignore
      run.log(2050.0, position("40000001", -105.0, -160.0))->ignore
      let {alerts} = run.log(2100.0, current)
      partial(
        alerts,
        [{"messageKey": "safeBubbleCell", "values": {"direction": "NW"}, "dueMs": 2100.0}],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, "safeBubbleCell", alertValues(alerts->Array.get(0))), Some(expected))
      partial(run.log(2200.0, current).alerts, [{"messageKey": "avoidShiftingBubbles"}])
    },
  )
)

[
  ("13A8", "Firearms", "8E5B", "northWatchOrb", "northAwayFromOrb", "nearNorthOrb"),
  ("13A9", "Maulskull", "8F4F", "global.stackMarker", "stackThree", "stackFive"),
]->Array.forEach(((seal, name, skill, cutStart, first, later)) =>
  verify(`uses seal evidence to determine the first ${seal} call`, () => {
    let line = Input.cast(skill, {id: "40000001", name}, None, None)
    let cut = enter(None)
    partial(cut.log(1000.0, line).alerts, [{"messageKey": cutStart}])
    partial(cut.log(2000.0, line).alerts, [{"messageKey": later}])
    let anchored = enter(None)
    anchored.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)->ignore
    partial(anchored.log(17000.0, line).alerts, [{"messageKey": first}])
    anchored.log(17500.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)->ignore
    partial(anchored.log(18000.0, line).alerts, [{"messageKey": later}])
    anchored.log(19000.0, `SystemLogMessage 29:80000001:7DC:0:${seal}:0`)->ignore
    partial(anchored.log(20000.0, line).alerts, [{"messageKey": first}])
  })
)

[
  ("8F47", "dodgeThenSides", "global.sides"),
  ("8F48", "dodgeThenSides", "global.sides"),
  ("8F49", "dodgeThenMiddle", "getMiddle"),
  ("8F4A", "dodgeThenMiddle", "getMiddle"),
]->Array.forEach(((id, dodge, move)) =>
  verify(
    `keeps the 10-second Shatter reminder and enables the heat warning afterward for ${id}`,
    () => {
      let run = enter(None)
      let hit = Input.action(id, maulskull, Some({targetIndex: 1.0, targetCount: 2.0}))
      let heat = Input.cast("8F65", maulskull, None, None)
      partial(
        run.log(1000.0, hit).alerts,
        [{"dueMs": 1000.0, "durationMs": 9000.0, "messageKey": dodge}],
      )
      equal(run.log(10999.0, heat).alerts, [])
      partial(run.tick(11000.0).alerts, [{"dueMs": 11000.0, "messageKey": move}])
      partial(
        run.log(11001.0, heat).alerts,
        [{"dueMs": 11001.0, "durationMs": 7000.0, "messageKey": "spreadAfter"}],
      )
    },
  )
)

[
  ("8F3E", 110.0, "global.leftThenRight", 10000.0),
  ("8F3E", 90.0, "global.rightThenLeft", 10000.0),
  ("8F58", 110.0, "knockbackLeftThenRight", 11000.0),
  ("8F58", 90.0, "knockbackRightThenLeft", 11000.0),
]->Array.forEach(((id, x, messageKey, durationMs)) =>
  verify(`uses the actual Stonecarver caster position for ${id} at x=${Float.toString(x)}`, () => {
    let run = enter(None)
    equal(run.log(1000.0, `263 107:40000001:${id}:100:100:0:0`).alerts, [])
    partial(
      run.log(2000.0, `263 107:40000001:${id}:${Float.toString(x)}:100:0:0`).alerts,
      [{"dueMs": 2000.0, "messageKey": messageKey, "durationMs": durationMs}],
    )
  })
)

verify("a new Maulskull opening cancels Shatter and its heat progression", () => {
  let run = enter(None)
  run.log(1000.0, Input.action("8F47", maulskull, None))->ignore
  run.log(5000.0, "SystemLogMessage 29:80000001:7DC:0:13A9:F")->ignore
  equal(run.tick(11000.0).alerts, [])
  equal(run.log(12000.0, Input.cast("8F65", maulskull, None, None)).alerts, [])
})
