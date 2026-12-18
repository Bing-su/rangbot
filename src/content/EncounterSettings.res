type group = {id: string, labelKey: string, descriptionKey?: string}
type choice = {
  value: string,
  labelKey: string,
  descriptionKey?: string,
  unavailableReasonKey?: string,
}
type fields = {
  id: string,
  labelKey: string,
  descriptionKey?: string,
  groupId?: string,
  unavailableReasonKey?: string,
}

@tag("kind")
type optionDefinition =
  | @as("select") Select({...fields, defaultValue: string, choices: array<choice>})
  | @as("boolean") Toggle({...fields, defaultValue: bool})

type definition = {titleKey: string, groups?: array<group>, options: array<optionDefinition>}
