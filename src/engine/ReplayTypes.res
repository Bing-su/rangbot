type context = {logLanguage: string, options?: dict<string>}
type metadata = {
  formatVersion: int,
  revision: string,
  encounterIds: array<string>,
  sourceId: string,
  context: context,
  contentLanguage: string,
}
type change = {inputIndex: int, logLanguage: string}
type input = OrderedInputCodec.source
type recording = {
  ...metadata,
  inputs: array<input>,
  logLanguageChanges?: array<change>,
}
