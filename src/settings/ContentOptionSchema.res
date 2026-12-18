open ZodSchema

type issue = {code: string, message: string}
type context
type group = EncounterSettings.group
type choice = EncounterSettings.choice

@send external inspect: (t<'value>, ('value, context) => unit) => t<'value> = "superRefine"
@send external report: (context, issue) => unit = "addIssue"
@val @scope("Object") external withFields: (dict<unknown>, 'base, 'extra) => 'combined = "assign"

let identifier = text()->matchText(/^[A-Za-z0-9_-]+$/)->limitText(64)
let textKey = text()->minText(1)
let choice: t<choice> = strict({
  "value": identifier,
  "labelKey": textKey,
  "descriptionKey": textKey->optional,
  "unavailableReasonKey": textKey->optional,
})
let common = {
  "id": identifier,
  "labelKey": textKey,
  "descriptionKey": textKey->optional,
  "groupId": identifier->optional,
  "unavailableReasonKey": textKey->optional,
}
let select: t<ContentOptions.optionDefinition> = strict(
  withFields(
    Dict.make(),
    common,
    {
      "kind": literal("select"),
      "defaultValue": identifier,
      "choices": choice->array->minItems(1),
    },
  ),
)
let toggle: t<ContentOptions.optionDefinition> = strict(
  withFields(
    Dict.make(),
    common,
    {
      "kind": literal("boolean"),
      "defaultValue": boolean(),
    },
  ),
)
let option = discriminated("kind", [select, toggle])
let group: t<group> = strict({
  "id": identifier,
  "labelKey": textKey,
  "descriptionKey": textKey->optional,
})
let inspectOptions = (settings: ContentOptions.settings, context) => {
  let issue = message => report(context, {code: "custom", message})
  let groups = settings.groups->Array.map((group: group) => group.id)->Set.fromArray
  let options =
    settings.options->Array.map(option => ContentOptions.fields(option).id)->Set.fromArray
  if (
    groups->Set.size != settings.groups->Array.length ||
      options->Set.size != settings.options->Array.length
  ) {
    issue("Content option and group IDs must be unique")
  }
  settings.options->Array.forEach(option => {
    let fields = ContentOptions.fields(option)
    fields.groupId->Option.forEach(group => {
      if !Set.has(groups, group) {
        issue("Unknown option group: " ++ group)
      }
    })
    switch option {
    | EncounterSettings.Select({choices, defaultValue}) =>
      let values = choices->Array.map((choice: choice) => choice.value)->Set.fromArray
      if values->Set.size != choices->Array.length || !Set.has(values, defaultValue) {
        issue("Invalid option choices/default: " ++ fields.id)
      }
    | EncounterSettings.Toggle(_) => ()
    }
  })
}

let contentSettingsSchema: t<ContentOptions.settings> = strict({
  "titleKey": textKey,
  "groups": group->array->default([]),
  "options": option->array->minItems(1)->maxItems(64),
})->inspect(inspectOptions)
