module Author = EncounterDefinition

type context = {event: LogEventTypes.event}
type aoe = NetworkAOEAbility
type aoeRule = {id: string, scope: Author.triggerScope, eventKind: aoe, condition: context => bool}
external bindAoe: aoeRule => Author.trigger = "%identity"

Vitest.verify("narrows real author callbacks to the selected log family", () => {
  let condition = ({event}: context) =>
    switch event {
    | StartsUsing({castTimeMs}) => castTimeMs == 1500.0
    | _ => false
    }
  let areaCondition = ({event}: context) =>
    switch event {
    | NetworkAOEAbility({lineType: Line22, effects}) =>
      effects->Array.get(1)->Option.map(effect => effect.LogEventTypes.value) == Some("565D0000")
    | _ => false
    }
  let movementCondition = ({event}: context) =>
    switch event {
    | ActorMove({x, moveType}) =>
      let _: float = x
      moveType == "0014"
    | _ => false
    }
  let definition: Author.definition<unit> = {
    id: "typed-events",
    zoneId: Zone("123"),
    triggers: [
      Author.onCast("cast", {abilityId: One("ABCD")}, Author.callout("cast"), ~condition),
      bindAoe({
        id: "action",
        scope: Encounter,
        eventKind: NetworkAOEAbility,
        condition: areaCondition,
      }),
      Author.bindMotion({id: "movement", eventKind: ActorMove, condition: movementCondition}),
    ],
  }
  let compiled = EncounterCompiler.compileEncounter(
    Author.compilerInput(definition),
    Some("timeline 2 \"Type contracts\" {}"),
    {en: "[messages]\ncast = \"Cast!\"", ko: "[messages]\ncast = \"시전!\""},
  )
  let parsed = ZodSchema.parse(SessionCodecs.encounterSchema, compiled.encounter)
  LogTest.equal(parsed.encounterLogRules->Array.length, 3)
})

@val @scope("Object") external alertKeys: Author.authoredAlert => array<string> = "keys"

Vitest.verify("partial callout options keep defaults without introducing absent fields", () => {
  let alert = Author.authoredAlert("spread", ~options={severity: Info})
  LogTest.equal(
    alert,
    {
      "messageKey": "spread",
      "speechKey": "spread",
      "severity": "info",
      "durationMs": 3000.0,
    },
  )
  // Equality can ignore undefined properties, but the strict encounter schema rejects them.
  LogTest.equal(alertKeys(alert)->Array.length, 4)
  let deadline = Author.authoredAlert("move", ~options={expiresAtMs: 5000.0, countdownMs: 2000.0})
  LogTest.equal(alertKeys(deadline)->Array.includes("durationMs"), false)
  LogTest.equal(
    deadline,
    {
      "messageKey": "move",
      "speechKey": "move",
      "severity": "alert",
      "expiresAtMs": 5000.0,
      "countdownMs": 2000.0,
    },
  )
})

Vitest.verify("explicit presentation leaves speech and duration absent for the consumer", () => {
  let alert = Author.explicitAlert({
    messageKey: "pair",
    severity: Info,
    values: dict{"player": Text("A"), "count": Numeric(2.0)},
  })
  LogTest.equal(
    alert,
    {
      "messageKey": "pair",
      "severity": "info",
      "values": {"player": "A", "count": 2.0},
    },
  )
  LogTest.equal(alertKeys(alert)->Array.length, 3)
})

Vitest.verify("cast and both action effect lines keep their own timing and conditions", () => {
  let match: Author.castMatch = {abilityId: Author.One("ABCD")}
  let condition = ({event}: context) =>
    switch event {
    | StartsUsing({castTimeMs}) => castTimeMs > 0.0
    | _ => true
    }
  let definition: Author.definition<unit> = {
    id: "warning-timing",
    zoneId: Zone("123"),
    triggers: [
      Author.onCast(
        "cast",
        match,
        Author.callout("move"),
        ~condition,
        ~delayMs=Fixed(250.0),
        ~suppressMs=1000.0,
      ),
      Author.onActionExecution(
        "resolve",
        {abilityId: One("ABCD")},
        Author.aoe(),
        ~condition=({event}) => event.sourceId == "40000001",
        ~delayMs=300.0,
        ~suppressMs=1500.0,
      ),
      Author.onActionEffect(
        "hit",
        match,
        Author.aoe(),
        ~condition,
        ~delayMs=500.0,
        ~suppressMs=2000.0,
      ),
    ],
  }
  let compiled = EncounterCompiler.compileEncounter(
    Author.compilerInput(definition),
    Some("timeline 2 \"Warnings\" {}"),
    {en: "[messages]\nmove = \"Move!\"", ko: "[messages]\nmove = \"이동!\""},
  )
  let parsed = ZodSchema.parse(SessionCodecs.encounterSchema, compiled.encounter)
  LogTest.equal(
    parsed.encounterLogRules->Array.map(rule => (
      rule.on.eventKind,
      rule.delayMs,
      rule.suppressMs,
      rule.condition->Option.isSome,
    )),
    [
      ("StartsUsing", Some(RuleTask.Constant(250.0)), Some(RuleTask.Constant(1000.0)), true),
      ("ActionExecution", Some(RuleTask.Constant(300.0)), Some(RuleTask.Constant(1500.0)), true),
      ("Ability", Some(RuleTask.Constant(500.0)), Some(RuleTask.Constant(2000.0)), true),
      ("NetworkAOEAbility", Some(RuleTask.Constant(500.0)), Some(RuleTask.Constant(2000.0)), true),
    ],
  )
})

Vitest.verify("status lead time uses the reported duration and never schedules in the past", () => {
  let delay = switch Author.beforeExpiry(3000.0) {
  | Computed(calculate) => calculate
  | Fixed(_) => panic("Expected a delay based on the gained status")
  }
  let remaining = durationMs =>
    delay({
      event: {
        sourceId: "40000001",
        targetId: "10000001",
        effectId: "953",
        target: "Player",
        durationMs,
      },
      world: WorldState.queries(WorldState.empty, 0.0, None),
    })
  LogTest.equal(remaining(8500.0), 5500.0)
  LogTest.equal(remaining(3000.0), 0.0)
  LogTest.equal(remaining(1000.0), 0.0)
})
