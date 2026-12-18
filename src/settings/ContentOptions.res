type optionDefinition = EncounterSettings.optionDefinition
type settings = {
  titleKey: string,
  groups: array<EncounterSettings.group>,
  options: array<optionDefinition>,
}
type value = unknown
type active = dict<value>
external fields: optionDefinition => EncounterSettings.fields = "%identity"

type keySchema
@module("#src/settings/TriggerOptions.res.js")
external triggerOptionKey: keySchema = "triggerOptionKey"
@send external readKey: (keySchema, string) => string = "parse"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
external activeValue: 'value => value = "%identity"

let optionStorageKey = (encounterId, optionId) =>
  readKey(triggerOptionKey, encounterId ++ "." ++ optionId)

let text = (keys, label, description, unavailable) => {
  keys->Array.push(label)
  description->Option.forEach(key => keys->Array.push(key))
  unavailable->Option.forEach(key => keys->Array.push(key))
}
let optionTextKeys = settings => {
  let keys = [settings.titleKey]
  settings.groups->Array.forEach(group => text(keys, group.labelKey, group.descriptionKey, None))
  settings.options->Array.forEach(option => {
    let fields = fields(option)
    text(keys, fields.labelKey, fields.descriptionKey, fields.unavailableReasonKey)
    switch option {
    | EncounterSettings.Select({choices}) =>
      choices->Array.forEach(choice =>
        text(keys, choice.labelKey, choice.descriptionKey, choice.unavailableReasonKey)
      )
    | EncounterSettings.Toggle(_) => ()
    }
  })
  keys
}

let optionValue = (option: optionDefinition, current) => {
  let invalid = value =>
    JsError.throwWithMessage("Invalid content option: " ++ fields(option).id ++ "=" ++ value)
  switch (option, current) {
  | (EncounterSettings.Toggle({defaultValue}), None) => defaultValue ? "true" : "false"
  | (EncounterSettings.Select({defaultValue}), None) => defaultValue
  | (EncounterSettings.Toggle(_), Some(value)) =>
    value == "true" || value == "false" ? value : invalid(value)
  | (EncounterSettings.Select({choices}), Some(value)) =>
    choices->Array.some(choice => choice.value == value) ? value : invalid(value)
  }
}

let empty: active = freeze(Dict.make())
let resolveContentOptions = (encounterId, settings, values) =>
  switch settings {
  | None => empty
  | Some(settings) =>
    settings.options
    ->Array.map(option => {
      let id = fields(option).id
      let key = optionStorageKey(encounterId, id)
      let value = optionValue(option, values->Dict.get(key))
      let active = switch option {
      | EncounterSettings.Toggle(_) => activeValue(value == "true")
      | EncounterSettings.Select(_) => activeValue(value)
      }
      (id, active)
    })
    ->Dict.fromArray
    ->freeze
  }
