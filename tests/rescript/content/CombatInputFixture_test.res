module Input = CombatInputFixture

Vitest.verify(
  "preserves explicit actor identity, effect count and fractional duration through the parser",
  () => {
    let source: Input.actor = {id: "40000007", name: "Boss"}
    let target: Input.actor = {id: "10FF0001", name: "Player"}
    let cast = Input.log(1.0, 50.0, Input.cast("A001", source, Some(target), None))
    let effect = Input.log(2.0, 60.0, Input.gain("DE6", source, target, Some("436"), Some(1.25)))
    let action = Input.log(3.0, 70.0, Input.action("A002", source, None))
    LogTest.matches(
      cast.line,
      {
        "kind": "event",
        "event": {
          "kind": "StartsUsing",
          "abilityId": "A001",
          "sourceId": source.id,
          "targetId": target.id,
        },
      },
    )
    LogTest.matches(
      effect.line,
      {
        "kind": "event",
        "event": {
          "kind": "GainsEffect",
          "count": "436",
          "durationMs": 1250.0,
          "targetId": target.id,
        },
      },
    )
    LogTest.matches(
      action.line,
      {
        "kind": "event",
        "event": {
          "kind": "Ability",
          "abilityId": "A002",
          "sourceId": source.id,
          "source": source.name,
        },
      },
    )
  },
)
