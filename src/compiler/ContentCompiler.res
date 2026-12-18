type contract = dict<array<string>>
type compiled = {
  catalogs: ContentCatalog.catalogs,
  messageContract: contract,
  timeline: option<TimelineTranslations.compiled>,
}

type fieldDictionary
@val @scope("Object")
external sections: ContentCatalog.catalog => array<(string, fieldDictionary)> = "entries"
@val @scope("Object") external keys: fieldDictionary => array<string> = "keys"
@val @scope("Object") external copy: (dict<unit>, dict<'value>) => dict<'value> = "assign"
@module("immer") external deepFreeze: ('value, @as(json`true`) _) => 'value = "freeze"

let mergeCatalog = (catalog: ContentCatalog.catalog, globals: ContentCatalog.catalog, language) => {
  sections(catalog)->Array.forEach(((section, entries)) =>
    entries
    ->keys
    ->Array.find(key => key->String.startsWith("global."))
    ->Option.forEach(key =>
      JsError.throwWithMessage(
        "Encounter catalog uses reserved global prefix: " ++
        language ++
        "/" ++
        section ++
        "/" ++
        key,
      )
    )
  )
  let messages = copy(Dict.make(), catalog.messages)
  let terms = copy(Dict.make(), catalog.terms)
  CatalogRules.entries(globals.messages)->Array.forEach(((key, message)) =>
    messages->Dict.set("global." ++ key, message)
  )
  CatalogRules.entries(globals.terms)->Array.forEach(((key, term)) => {
    if ContentCatalog.own(globals.messages, key) {
      JsError.throwWithMessage(
        "Global message and term share a public key: " ++ language ++ "/" ++ key,
      )
    }
    terms->Dict.set("global." ++ key, term)
  })
  {...catalog, messages, terms}
}
let mergeCatalogs = (
  local: ContentCatalog.catalogs,
  globals: ContentCatalog.catalogs,
): ContentCatalog.catalogs => {
  let result: ContentCatalog.catalogs = {
    en: mergeCatalog(local.en, globals.en, "en"),
    ko: mergeCatalog(local.ko, globals.ko, "ko"),
  }
  deepFreeze(result)
}

type compileMerged = (ContentCatalog.catalogs, option<string>) => compiled
let compileMergedContent: compileMerged = (catalogs, source) => {
  catalogs,
  messageContract: ContentMessages.messageContract(catalogs),
  timeline: source->Option.map(source =>
    TimelineTranslations.resolveTimelineTranslations(source, [catalogs.en, catalogs.ko])
  ),
}

type compile = (ContentCatalog.catalogs, ContentCatalog.catalogs, option<string>) => compiled
let compileContent: compile = (local, globals, source) =>
  compileMergedContent(mergeCatalogs(local, globals), source)
