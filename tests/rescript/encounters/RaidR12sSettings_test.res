open EncounterTimelineScenario

let raid = registration("dt-raid-r12s")
let settings = LindwurmSettings.settings
@get external options: RuleTask.triggerContext => ContentOptions.active = "options"
@send external matchesError: (Vitest.matcher, string) => unit = "toThrow"
external authoredOptions: ContentOptions.active => LindwurmState.options = "%identity"

let defaults = option =>
  switch option {
  | EncounterSettings.Toggle({defaultValue}) => ContentOptions.activeValue(defaultValue)
  | EncounterSettings.Select({defaultValue}) => ContentOptions.activeValue(defaultValue)
  }

check(
  "r12s-settings",
  "applies every R12S default and exposes typed options to the encounter",
  () => {
    let actual = CombatSession.create(raid.encounter, None).triggerContext->options
    settings.options->Array.forEach(option =>
      equal(actual->Dict.get(ContentOptions.fields(option).id), Some(defaults(option)))
    )
    let configuration: LindwurmState.options = authoredOptions(actual)
    let _replication: LindwurmReplicationModel.strategy = configuration.replication2Strategy
    let _uptime: bool = configuration.uptimeKnockbackStrat
  },
)

settings.options->Array.forEach(option => {
  let id = ContentOptions.fields(option).id
  let key = `dt-raid-r12s.${id}`
  let choices = switch option {
  | EncounterSettings.Toggle(_) => ["true", "false"]
  | EncounterSettings.Select({choices}) => choices->Array.map(choice => choice.value)
  }
  let create = value =>
    CombatSession.create(
      raid.encounter,
      Some({logLanguage: "en", options: Dict.fromArray([(key, value)])}),
    )
  choices->Array.forEach(value =>
    check(
      "r12s-settings",
      `reads ${id}=${value}`,
      () => {
        let expected = switch option {
        | EncounterSettings.Toggle(_) => ContentOptions.activeValue(value == "true")
        | EncounterSettings.Select(_) => ContentOptions.activeValue(value)
        }
        equal(create(value).triggerContext->options->Dict.get(id), Some(expected))
      },
    )
  )
  check("r12s-settings", `reports malformed ${id} instead of choosing a strategy`, () =>
    Vitest.expect(() => create("invalid"))->matchesError("Invalid content option")
  )
})
