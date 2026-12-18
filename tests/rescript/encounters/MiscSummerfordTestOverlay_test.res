open EncounterTimelineScenario
let registered = registration("summerford")
let encounter = registered.encounter
["rangbot overlay", "여름여울 오버레이"]->Array.forEach(command =>
  check(
    "summerford-test-overlay",
    `delivers concurrent severity, icon and diagram samples for ${command}`,
    () => {
      let entered = CombatSession.step(
        CombatSession.create(encounter, None),
        Replay.raw({"kind": "zoneSnapshot", "zoneId": "86", "sequence": 1.0, "elapsedMs": 0.0}),
      )
      let shown = CombatSession.step(
        entered,
        Replay.raw({
          "kind": "log",
          "sequence": 2.0,
          "elapsedMs": 1.0,
          "line": `[12:00:00.000] ChatLog 00:0038::${command}`,
        }),
      )
      partial(
        shown.alerts,
        [
          Replay.raw({"severity": "info", "icon": "status.info", "durationMs": 8000.0}),
          Replay.raw({"severity": "alarm", "icon": "status.warning", "durationMs": 6000.0}),
          Replay.raw({
            "severity": "alert",
            "icon": "mechanic.stack",
            "durationMs": 10000.0,
            "instruction": {"reference": {"kind": "arena", "north": "top"}},
          }),
        ],
      )
      equal(
        CombatSession.step(
          shown,
          Replay.raw({"kind": "sourceLost", "sequence": 3.0, "elapsedMs": 2.0}),
        ).alerts,
        [],
      )
    },
  )
)
