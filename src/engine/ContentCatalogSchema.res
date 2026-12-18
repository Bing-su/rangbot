open ZodSchema

@unboxed
type translation = Text(string) | Alternatives(array<string>)
type translations = dict<translation>
type dictionary = dict<string>
type catalog = {
  logText: translations,
  messages: translations,
  settings: dictionary,
  names: translations,
  terms: dictionary,
  timeline: translations,
}
type tuple
type reference = {applyPostProcessor?: bool, lng?: string, ns?: string}
@module("zod") @scope("z") external tuple: array<t<string>> => tuple = "tuple"
@module("zod") @scope("z") external lazyValue: (unit => t<'value>) => t<'value> = "lazy"
@send external rest: (tuple, t<string>) => t<array<string>> = "rest"

let nonempty = text()->minText(1)
let translations = (values): t<translation> =>
  union([variant(values), variant(tuple([values])->rest(values))])
let dictionary = record(nonempty, translations(nonempty))
let strings = record(nonempty, nonempty)
let timeline = record(nonempty, translations(text()))
let catalogSchema: t<catalog> = strict({
  "logText": dictionary->default(Dict.make()),
  "messages": dictionary->default(Dict.make()),
  "settings": strings->default(Dict.make()),
  "names": dictionary->default(Dict.make()),
  "terms": strings->default(Dict.make()),
  "timeline": timeline->default(Dict.make()),
})
let referenceOptions: t<reference> = strict({
  "applyPostProcessor": literal(false)->optional,
  "lng": text()->optional,
  "ns": literal("translation")->optional,
})
@unboxed type rec entry = Message(string) | Table(dict<entry>)
let rec uiDictionary = (): t<dict<entry>> =>
  record(
    text()->matchText(/^[\w-]+$/),
    union([variant(nonempty), variant(lazyValue(uiDictionary))]),
  )
let uiCatalog = uiDictionary()
