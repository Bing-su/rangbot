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
      Author.onCast(
        "cast",
        {abilityId: One("ABCD")},
        Author.callout("cast"),
        ~options={condition: condition},
      ),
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
