type schema<'value>
type values = TriggerMatch.value
type fields = TriggerMatch.t
type mode = TriggerMatch.textMode
@unboxed type textValues = Text(string) | Alternatives(array<string>)
type direct = {value?: textValues, logText?: string, mode: mode}
type result = {eventKind: string, match: fields, textMode: option<mode>}
type compiled = {on: result, phases: option<array<values>>}
type resolver = {translated: fields => fields, bind: (string, string, fields, fields) => compiled}

@module("../engine/chat/ChatRuleCodecs.res.js") external chatText: schema<string> = "chatText"
@module("../engine/chat/ChatRuleCodecs.res.js") external chatTextMode: schema<mode> = "chatTextMode"
@module("zod") @scope("z") external string: unit => schema<string> = "string"
@module("zod") @scope("z") external array: schema<'item> => schema<array<'item>> = "array"
@module("zod") @scope("z") external strict: 'fields => schema<'value> = "strictObject"
@module("zod") @scope("z")
external textUnion: ((schema<string>, schema<array<string>>)) => schema<textValues> = "union"
@module("zod") @scope("z") external union: array<schema<'value>> => schema<'value> = "union"
@send external required: schema<'value> => schema<'value> = "nonempty"
@send external default: (schema<'value>, 'value) => schema<'value> = "default"
@send external transform: (schema<'value>, 'value => 'other) => schema<'other> = "transform"
@send external parse: (schema<'value>, 'raw) => 'value = "parse"
@module("es-toolkit") external omit: (fields, array<string>) => fields = "omit"
@val @scope("Object") external merge: (fields, fields, fields) => fields = "assign"
@val @scope("Object") external entries: fields => array<(string, values)> = "entries"

let textMode = chatTextMode->default(RuleMatcher.Exact)
let textSchema: schema<textValues> = textUnion((chatText, array(chatText)->required))
let authoredText = union([
  textSchema->transform((value): direct => {value, mode: RuleMatcher.Exact}),
  strict({"logText": string()->required, "mode": textMode}),
  strict({"value": textSchema, "mode": textMode}),
])
let empty: fields = Dict.make()

let observedKinds = eventKind =>
  eventKind == "ActionEffect" ? ["Ability", "NetworkAOEAbility"] : [eventKind]

let create = (catalogs: ContentCatalog.catalogs) => {
  let languages = [catalogs.en, catalogs.ko]
  let logText = TimelineTranslations.resolveLogText([catalogs.en.logText, catalogs.ko.logText])
  let names = Map.make()
  let resolveName = value => {
    if !(names->Map.has(value)) {
      names->Map.set(value, TimelineTranslations.nameValues(languages, value, None))
    }
    names->Map.get(value)->Option.flatMap(value => value)
  }
  let translated = fields =>
    entries(fields)
    ->Array.map(((field, value)) => {
      if !(TimelineTranslations.timelineNameFields->Set.has(field)) {
        (field, value)
      } else {
        let choices =
          TriggerMatch.alternatives(Some(value))->Array.map(entry =>
            entry->Option.flatMap(TriggerMatch.scalarString)
          )
        let patterns = choices->Array.map(choice => choice->Option.flatMap(resolveName))
        if patterns->Array.every(Option.isNone) {
          (field, value)
        } else {
          let alternatives =
            choices
            ->Array.mapWithIndex((choice, index) => {
              switch patterns->Array.getUnsafe(index) {
              | Some(patterns) => patterns
              | None => choice->Option.mapOr([], choice => [TranslationRules.escape(choice)])
              }
            })
            ->Array.flat
          (field, TriggerMatch.aValue({"patterns": [alternatives]}))
        }
      }
    })
    ->Dict.fromArray
  let gameLog = (common, specific) => {
    common->Dict.get("text")->Option.forEach(value => parse(textSchema, value)->ignore)
    switch specific->Dict.get("text") {
    | None => (specific, Some(RuleMatcher.Exact))
    | Some(text) =>
      let authored = parse(authoredText, text)
      let text = switch authored.logText {
      | Some(key) => parse(textSchema, logText(key))
      | None => authored.value->Option.getOrThrow
      }
      let replacement = dict{"text": TriggerMatch.aValue(text)}
      (merge(Dict.make(), specific, replacement), Some(authored.mode))
    }
  }
  let bind = (eventKind, id, common, specific) => {
    let (specific, textMode) = eventKind == "gameLog" ? gameLog(common, specific) : (specific, None)
    let fields = TriggerMatch.combine(
      translated(common),
      translated(specific),
      {eventKind, id, ?textMode},
    )
    let phases =
      fields
      ->Dict.get("phase")
      ->Option.map(value => TriggerMatch.alternatives(Some(value))->Array.filterMap(value => value))
    {on: {eventKind, match: omit(fields, ["phase"]), textMode}, phases}
  }
  {bind, translated}
}
