module Catalog = ContentCatalog
module I18n = I18nextRuntime
module Rules = CatalogRules

@unboxed type value = RuleTask.value = Text(string) | Number(float)
type values = RuleTask.values
type messageOptions = {language?: string, values?: values}
type cache<'key, 'value>
type resource = {translation: Catalog.dictionary}
type resources = {en: resource, ko: resource}
type catalogState = {catalogs: Catalog.catalogs, mutable missingReference: bool}
type localeOptions = {
  fallbackLng: string,
  initAsync: bool,
  interpolation: I18n.interpolation,
  keySeparator: bool,
  lng: string,
  nsSeparator: bool,
  parseMissingKeyHandler: (string, option<string>) => string,
  resources: resources,
}
type validator<'value>
type parsed<'value> = {data: option<'value>}
type missingHandler = (string, unknown) => string
type replacements
type replacementOptions = {lng: string, ns: string, missingInterpolationHandler: missingHandler}
type translationOptions = {
  lng: string,
  missingInterpolationHandler: missingHandler,
  ns: string,
  replace: replacements,
  returnDetails: bool,
  defaultValue?: string,
}
type rendered = {usedLng: string, res: string}
type missingReason = | @as("reference") Reference | @as("parameters") Parameters
@tag("kind")
type translation =
  | @as("missing")
  Missing({
      key: string,
      language?: string,
      namespace?: string,
      parameters?: array<string>,
      reason?: missingReason,
    })
  | @as("translated") Translated({language: string, text: string})

@new external weakMap: unit => cache<'key, 'value> = "WeakMap"
@send external get: (cache<'key, 'value>, 'key) => option<'value> = "get"
@send external set: (cache<'key, 'value>, 'key, 'value) => unit = "set"
@val @scope("Object")
external withReplacements: (dict<unit>, option<values>, replacementOptions) => replacements =
  "assign"
@module("zod") @scope("z") external stringCodec: unit => validator<string> = "string"
@module("zod") @scope("z") external numberCodec: unit => validator<float> = "number"
@send external safeParse: (validator<'value>, unknown) => parsed<'value> = "safeParse"
@module("es-hangul") external josa: (string, string) => string = "josa"
@val external numberText: float => string = "String"
@val @scope("Array") external isArray: unknown => bool = "isArray"
external groups: unknown => array<unknown> = "%identity"
@send external replaceText: (string, RegExp.t, string) => string = "replace"
external localeText: Catalog.locale => string = "%identity"

let stringCodec = stringCodec()
let numberCodec = numberCodec()
let josaPairs = [
  "이/가",
  "을/를",
  "은/는",
  "으로/로",
  "와/과",
  "이나/나",
  "이란/란",
  "아/야",
  "이랑/랑",
  "이에요/예요",
  "으로서/로서",
  "으로써/로써",
  "으로부터/로부터",
  "이라/라",
]
let formatJosa = (pair, value) =>
  switch safeParse(stringCodec, value).data {
  | Some(text) => josa(text, pair)
  | None => safeParse(numberCodec, value).data->Option.mapOr("", numberText)
  }

let instances = weakMap()
let createContentI18n = (language, catalogs: Catalog.catalogs) => {
  let state = {catalogs, missingReference: false}
  Rules.catalogRules(catalogs.en)->ignore
  Rules.catalogRules(catalogs.ko)->ignore
  let options: localeOptions = {
    fallbackLng: "en",
    initAsync: false,
    interpolation: {escapeValue: false},
    keySeparator: false,
    lng: language,
    nsSeparator: false,
    parseMissingKeyHandler: (_key, defaultValue) => {
      if defaultValue->Option.isNone {
        state.missingReference = true
      }
      defaultValue->Option.getOr("")
    },
    resources: {
      en: {translation: Rules.messagesFor(Catalog.English, catalogs.en)},
      ko: {translation: Rules.messagesFor(Catalog.Korean, catalogs.ko)},
    },
  }
  let instance = I18n.configure(
    options,
    I18n.requireInitialization("Could not initialize the content catalog"),
  )
  if !I18n.initialized(instance) {
    JsError.throwWithMessage("Content catalogs must initialize from bundled resources")
  }
  I18n.services(instance).formatter->Option.forEach(formatter =>
    josaPairs->Array.forEach(pair =>
      I18n.addFormatter(formatter, "josa-" ++ pair, formatJosa(pair, _))
    )
  )
  ContentMessages.validate(ContentMessages.createAnalysis(catalogs))
  set(instances, instance, state)
  instance
}
let missingParameter = (missing, _text, matched) => {
  if isArray(matched) {
    groups(matched)
    ->Array.get(1)
    ->Option.flatMap(value => safeParse(stringCodec, value).data)
    ->Option.forEach(value => {
      let key = replaceText(value, /,.*/, "")->String.trim
      missing->Set.add(key)->ignore
    })
  }
  ""
}

let renderContent = (instance, key, options: messageOptions, template) => {
  let state = switch get(instances, instance) {
  | Some(state) => state
  | None => JsError.throwWithMessage("Translation requires a content i18next instance")
  }
  state.missingReference = false
  let language = options.language->Option.getOr(I18n.language(instance))
  let namespace = template->Option.isNone ? "translation" : "timeline"
  if template->Option.isNone && !I18n.exists(instance, key, {lng: language, ns: namespace}) {
    Missing({key: key})
  } else {
    let missing = Set.make()
    let handler = (text, matched) => missingParameter(missing, text, matched)
    // The copied replacements share missing-value reporting with nested calls.
    let translation: translationOptions = {
      lng: language,
      missingInterpolationHandler: handler,
      ns: namespace,
      replace: withReplacements(
        Dict.make(),
        options.values,
        {
          lng: language,
          ns: namespace,
          missingInterpolationHandler: handler,
        },
      ),
      returnDetails: true,
    }
    let translation = switch template {
    | None => translation
    | Some(value) => {...translation, defaultValue: value}
    }
    let result: rendered = I18n.translate(instance, key, translation)
    let reportedLanguage = template->Option.isNone ? result.usedLng : language
    if state.missingReference {
      Missing({key, language, namespace, reason: Reference})
    } else if missing->Set.size > 0 {
      Missing({
        key,
        language: reportedLanguage,
        namespace,
        parameters: missing->Set.values->Array.fromIterator,
        reason: Parameters,
      })
    } else {
      Translated({language: reportedLanguage, text: result.res})
    }
  }
}
let defaultOptions: messageOptions = {}
let translate = (instance, key, options) =>
  renderContent(instance, key, options->Option.getOr(defaultOptions), None)
let translateTimeline = (instance, source, options) => {
  let state = switch get(instances, instance) {
  | Some(state) => state
  | None => JsError.throwWithMessage("Timeline translation requires a content i18next instance")
  }
  let options: messageOptions = options->Option.getOr(defaultOptions)
  let locale = options.language->Option.getOr(I18n.language(instance))->Catalog.displayLocale
  let result = Rules.timelineTemplate(Catalog.pick(state.catalogs, locale), source)
  let language = result.matched ? localeText(locale) : "en"
  renderContent(instance, source, {language, values: ?options.values}, Some(result.text))
}
let createI18n = (language, catalogs) =>
  Promise.make((resolve, _) => resolve(createContentI18n(language, catalogs)))
let lazyI18n = (language, catalogs) => {
  let cache = ref(None)
  () => {
    switch cache.contents {
    | Some(instance) => instance
    | None =>
      let instance = createContentI18n(language, catalogs())
      cache := Some(instance)
      instance
    }
  }
}
let term = (catalog, key) => Catalog.resolveTerms(catalog).lookup(key)

type translateMessage = (I18n.instance, string, option<messageOptions>) => translation
type inspectRules = (
  Catalog.catalog,
  TranslationRules.kind,
  array<string>,
) => array<TranslationRules.conflict>
type api = {
  createI18n: (string, Catalog.catalogs) => promise<I18n.instance>,
  lazyI18n: (string, unit => Catalog.catalogs) => unit => I18n.instance,
  hasJobLabel: float => bool,
  inspectParameters: Catalog.catalogs => array<ContentMessages.parameterDifference>,
  namePattern: (Catalog.catalog, string) => option<string>,
  inspectRules: inspectRules,
  messageParameters: (Catalog.catalogs, string) => array<string>,
  messageContract: Catalog.catalogs => dict<array<string>>,
  readCatalog: string => Catalog.catalog,
  term: (Catalog.catalog, string) => string,
  translate: translateMessage,
  translateTimeline: translateMessage,
  timelineText: (Catalog.catalog, string) => TranslationRules.result,
}
let content: api = {
  createI18n,
  lazyI18n,
  hasJobLabel: Rules.hasJobLabel,
  inspectParameters: ContentMessages.inspectParameters,
  namePattern: Rules.namePattern,
  inspectRules: Rules.inspectRules,
  messageParameters: ContentMessages.messageParameters,
  messageContract: ContentMessages.messageContract,
  readCatalog: Catalog.read,
  term,
  translate,
  translateTimeline,
  timelineText: Rules.timelineText,
}
