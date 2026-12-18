module I18n = I18nextRuntime
module Catalog = ContentCatalog
type refinement
@unboxed
type rec entry = ContentCatalogSchema.entry =
  | Message(string)
  | Table(dict<entry>)
type catalog = dict<entry>
type resource = {translation: catalog}
type resources = {en: resource, ko: resource}
type options = {
  fallbackLng: string,
  interpolation: I18n.interpolation,
  lng: string,
  resources: resources,
}
@tag("code")
type issue =
  | @as("unrecognized_keys") UnknownKeys({keys: array<string>, path: array<string>})
  | @as("custom") Custom({message: string, path: array<string>})

@module("./locales/en.toml?raw") external english: string = "default"
@module("./locales/ko.toml?raw") external korean: string = "default"
let uiCatalog = ContentCatalogSchema.uiCatalog
@module("smol-toml") external parseToml: string => unknown = "parse"
@send
external refine: (ZodSchema.t<catalog>, (catalog, refinement) => unit) => ZodSchema.t<catalog> =
  "superRefine"
@send external issue: (refinement, issue) => unit = "addIssue"

let checkPlaceholders = (source, translation, context, path) => {
  let expected = MessagePlaceholders.collect(source)
  let actual = MessagePlaceholders.collect(translation)
  if !MessagePlaceholders.same(expected, actual) {
    let names = expected->Set.values->Array.fromIterator->Array.join(", ")
    issue(
      context,
      Custom({
        path,
        message: "Expected the English placeholders: " ++ (names == "" ? "(none)" : names),
      }),
    )
  }
}
let rec validate = (source, translated, context, path) =>
  translated
  ->CatalogRules.entries
  ->Array.forEach(((key, value)) => {
    let child = path->Array.concat([key])
    switch (Catalog.get(source, key), value) {
    | (None, _) => issue(context, UnknownKeys({keys: [key], path}))
    | (Some(Message(source)), Message(translation)) =>
      checkPlaceholders(source, translation, context, child)
    | (Some(Table(source)), Table(translation)) => validate(source, translation, context, child)
    | (Some(Message(_)), Table(_)) =>
      issue(context, Custom({path: child, message: "Expected a message"}))
    | (Some(Table(_)), Message(_)) =>
      issue(context, Custom({path: child, message: "Expected a table"}))
    }
  })

type create = (string, option<Catalog.sources>) => promise<I18n.instance>
let defaults: Catalog.sources = {en: english, ko: korean}
let createI18n: create = async (language, catalogs) => {
  let catalogs = catalogs->Option.getOr(defaults)
  let instance = I18n.create()
  let fallback = ZodSchema.parse(uiCatalog, parseToml(catalogs.en))
  let localized = refine(uiCatalog, (translated, context) =>
    validate(fallback, translated, context, [])
  )
  await I18n.init(
    instance,
    {
      fallbackLng: "en",
      interpolation: {escapeValue: false},
      lng: language,
      resources: {
        en: {translation: fallback},
        ko: {translation: ZodSchema.parse(localized, parseToml(catalogs.ko))},
      },
    },
  )
  EncounterRegistry.registry->Array.forEach(encounter => {
    if encounter.settings->Option.isSome {
      let namespace = "content:" ++ encounter.id
      let bundles = encounter.catalogs
      I18n.addResourceBundle(instance, "en", namespace, bundles.en.settings)
      I18n.addResourceBundle(instance, "ko", namespace, bundles.ko.settings)
    }
  })
  instance
}
