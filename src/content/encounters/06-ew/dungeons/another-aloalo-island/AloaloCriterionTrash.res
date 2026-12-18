open EncounterDefinition
module Fight = AloaloCriterionState
module Input = CombatContext
type context = Fight.context
type state = Fight.state

let kiwakinLeadHook_postRun = (context: context): decision<state> => {
  let alert = Input.isYou(context)
    ? authoredAlert("tripleBusterOnYou")
    : authoredAlert(
        "tripleBusterOnPlayer",
        ~options={severity: Info, values: dict{"player": Input.targetName(context.event)}},
      )
  {alerts: [alert]}
}
let woodGolemInterrupt_condition = ({world}: context) => world.player.hasCapability("silence")
let woodGolemInterrupt_postRun = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(
      "global.interruptTarget",
      ~options={severity: Alarm, values: dict{"target": event.source}},
    ),
  ],
}
let woodGolemTornado_postRun = (context: context): decision<state> => {
  let alert = Input.isYou(context)
    ? authoredAlert("tornadoOnYou")
    : authoredAlert(
        "global.awayFromPlayer",
        ~options={severity: Info, values: dict{"player": Input.targetName(context.event)}},
      )
  {alerts: [alert]}
}
let tornadoBind_condition = ({world}: context) => world.player.hasCapability("cleanse")
let tornadoBind_postRun = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(
      "global.esunaPlayer",
      ~options={severity: Info, values: dict{"player": Input.targetName(event)}},
    ),
  ],
}
let enrage = onCast(
  "islekeeper-ancient-quaga-enrage",
  {abilityId: One("8C2F"), source: "Aloalo Islekeeper"},
  callout("islekeeperAncientQuagaEnrage", ~options={severity: Alarm}),
)
let rules = (idFor: CriterionActions.idFor, savage) =>
  [
    bindAbility({
      id: "kiwakin-lead-hook",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("8C6E")), source: "Aloalo Kiwakin"},
      postRun: kiwakinLeadHook_postRun,
    }),
    onCast(
      "monk-hydroshot",
      {abilityId: One(idFor("8C65")), source: "Aloalo Monk"},
      callout("global.knockbackOnYou", ~options={severity: Info}),
      ~options={condition: Input.isYou},
    ),
    bindAbility({
      id: "wood-golem-interrupt",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("8C4C")), source: "Aloalo Wood Golem"},
      condition: woodGolemInterrupt_condition,
      postRun: woodGolemInterrupt_postRun,
    }),
    bindAbility({
      id: "wood-golem-tornado",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("8C4D")), source: "Aloalo Wood Golem"},
      postRun: woodGolemTornado_postRun,
    }),
    bindEffect({
      id: "tornado-bind",
      eventKind: GainsEffect,
      match: {effectId: One("EC0")},
      condition: tornadoBind_condition,
      postRun: tornadoBind_postRun,
    }),
  ]->Array.concat(savage ? [] : [enrage])
