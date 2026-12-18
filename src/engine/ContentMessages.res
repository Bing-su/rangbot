module Catalog = ContentCatalog
module Rules = CatalogRules
module I18n = I18nextRuntime

type referenceOptions = {lng?: string}
type codec<'value>
type definition = {locale: Catalog.locale, value: Catalog.translation}
type analysis = {
  catalogs: Catalog.catalogs,
  keys: Map.t<Catalog.locale, array<string>>,
  references: Map.t<string, array<string>>,
  parameters: Map.t<string, array<string>>,
}
type referenceInit = {initAsync: bool, lng: string, resources: dict<unit>}
type parameterDifference = {
  actual: array<string>,
  alternative: int,
  expected: array<string>,
  key: string,
  locale: Catalog.locale,
}
type localizedDictionaries = {en: dict<string>, ko: dict<string>}

@module("./ContentCatalogSchema.res.js")
external referenceOptions: codec<referenceOptions> = "referenceOptions"
@module("zod") @scope("z") external stringCodec: unit => codec<string> = "string"
@module("es-toolkit") external escapeRegExp: string => string = "escapeRegExp"
@send external parse: (codec<'value>, unknown) => 'value = "parse"
@send external split: (string, RegExp.t) => array<string> = "split"
@new external regex: string => RegExp.t = "RegExp"
@val @scope("Object")
external combinedKeys: (
  dict<unit>,
  Catalog.dictionary,
  Catalog.translations,
  Catalog.translations,
) => dict<unit> = "assign"

let init: referenceInit = {initAsync: false, lng: "en", resources: Dict.make()}
// Reuse i18next's nesting parser for the same reference grammar used during rendering.
let parser = I18n.configure(
  init,
  I18n.requireInitialization("Could not initialize the message reference parser"),
)
let keyCodec = stringCodec()
let localeName = locale => locale == Catalog.English ? "en" : "ko"
let cacheKey = (locale, key) => localeName(locale) ++ "/" ++ key
let createAnalysis = catalogs => {
  catalogs,
  keys: Map.make(),
  references: Map.make(),
  parameters: Map.make(),
}

let messageDefinition = (catalogs, requested, key) => {
  let candidate = locale => {
    let catalog = Catalog.pick(catalogs, locale)
    let value = switch Catalog.get(catalog.messages, key) {
    | None => Catalog.get(Rules.jobsFor(locale), key)->Option.map(value => Catalog.Text(value))
    | value => value
    }
    value->Option.map(value => {locale, value})
  }
  switch candidate(requested) {
  | None if requested != Catalog.English => candidate(Catalog.English)
  | value => value
  }
}

let catalogKeys = (analysis, locale) =>
  switch analysis.keys->Map.get(locale) {
  | Some(keys) => keys
  | None =>
    let messages = Catalog.pick(analysis.catalogs, locale).messages
    let keys =
      combinedKeys(
        Dict.make(),
        Rules.jobsFor(Catalog.English),
        analysis.catalogs.en.messages,
        messages,
      )->Dict.keysToArray
    analysis.keys->Map.set(locale, keys)
    keys
  }

let referenceKeys = (analysis, locale, key) => {
  if !(key->String.includes("{{")) {
    [key]
  } else {
    let identity = cacheKey(locale, key)
    switch analysis.references->Map.get(identity) {
    | Some(matches) => matches
    | None =>
      let pattern = regex(
        "^" ++ split(key, /\{\{[^}]+\}\}/g)->Array.map(escapeRegExp)->Array.join(".*") ++ "$",
      )
      let matches = catalogKeys(analysis, locale)->Array.filter(key => RegExp.test(pattern, key))
      if matches->Array.length == 0 {
        JsError.throwWithMessage("Missing message reference: " ++ identity)
      }
      analysis.references->Map.set(identity, matches)
      matches
    }
  }
}

let rec templateParameters = (analysis, locale, message, visiting) => {
  let templateKey = cacheKey(locale, message)
  switch analysis.parameters->Map.get(templateKey) {
  | Some(cached) => cached->Array.copy
  | None =>
    let catalog = Catalog.pick(analysis.catalogs, locale)
    let expanded = Rules.expandMessageTerms(catalog, message)
    let required = MessagePlaceholders.collect(expanded)
    I18n.nest(
      I18n.services(parser).interpolator,
      expanded,
      (nestedKey, rawOptions) => {
        let key = parse(keyCodec, nestedKey)
        let options = parse(referenceOptions, rawOptions)
        let requested = options.lng->Option.mapOr(locale, Catalog.displayLocale)
        // A dynamic nested key can choose any matching child, including a fallback.
        referenceKeys(analysis, requested, key)->Array.forEach(referenceKey => {
          switch messageDefinition(analysis.catalogs, requested, referenceKey) {
          | None =>
            JsError.throwWithMessage(
              "Missing message reference: " ++ cacheKey(requested, referenceKey),
            )
          | Some(definition) =>
            let identity = cacheKey(definition.locale, referenceKey)
            if visiting->Set.has(identity) {
              let cycle =
                visiting
                ->Set.values
                ->Array.fromIterator
                ->Array.concat([identity])
                ->Array.join(" -> ")
              JsError.throwWithMessage("Circular message reference: " ++ cycle)
            }
            definition.value
            ->Catalog.alternatives
            ->Array.forEachWithIndex((alternative, index) => {
              let stack = visiting->Set.values->Set.fromIterator
              stack->Set.add(identity)->ignore
              let nested = templateParameters(analysis, definition.locale, alternative, stack)

              // Validate every alternative. The first one defines the runtime argument contract.
              if index == 0 {
                nested->Array.forEach(parameter => required->Set.add(parameter)->ignore)
              }
            })
          }
        })
        "reference"
      },
      Dict.make(),
    )->ignore
    let result = required->Set.values->Array.fromIterator
    result->Array.sort(String.compare)
    analysis.parameters->Map.set(templateKey, result)
    result->Array.copy
  }
}

let parametersIn = (analysis, locale, key, message) =>
  templateParameters(analysis, locale, message, Set.fromArray([cacheKey(locale, key)]))

let parametersForMessage = (analysis, key) =>
  Catalog.get(analysis.catalogs.en.messages, key)
  ->Option.flatMap(Catalog.first)
  ->Option.mapOr([], message => parametersIn(analysis, Catalog.English, key, message))

let validate = analysis =>
  Catalog.allLocales->Array.forEach(locale => {
    let catalog = Catalog.pick(analysis.catalogs, locale)
    catalog.messages
    ->Rules.entries
    ->Array.forEach(((key, value)) =>
      Catalog.alternatives(value)->Array.forEach(
        message => parametersIn(analysis, locale, key, message)->ignore,
      )
    )
  })

let messageParameters = (catalogs, key) => parametersForMessage(createAnalysis(catalogs), key)
let messageContract = (catalogs: Catalog.catalogs) => {
  // Validation owns its reference caches so an edited catalog always gets a fresh analysis.
  Rules.catalogRules(catalogs.en)->ignore
  Rules.catalogRules(catalogs.ko)->ignore
  let analysis = createAnalysis(catalogs)
  validate(analysis)
  catalogs.en.messages
  ->Dict.keysToArray
  ->Array.map(key => (key, parametersForMessage(analysis, key)))
  ->Rules.fromEntries
}

let inspectParameters = (catalogs: Catalog.catalogs) => {
  let baseline = Rules.displayDictionary(catalogs.en.messages)
  let analysis = createAnalysis(catalogs)
  Catalog.allLocales->Array.flatMap(locale => {
    let catalog = Catalog.pick(catalogs, locale)
    catalog.messages
    ->Rules.entries
    ->Array.flatMap(((key, value)) =>
      switch Catalog.get(baseline, key) {
      | None => []
      | Some(source) =>
        let expected = parametersIn(analysis, Catalog.English, key, source)
        Catalog.alternatives(value)
        ->Array.mapWithIndex(
          (message, alternative) => {
            let actual = parametersIn(analysis, locale, key, message)
            {actual, alternative, expected, key, locale}
          },
        )
        ->Array.filter(difference => difference.actual != difference.expected)
      }
    )
  })
}
