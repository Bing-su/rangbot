type locale = | @as("en") English | @as("ko") Korean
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
type catalogs = {en: catalog, ko: catalog}
type sources = {en: string, ko: string}
type terms = {lookup: string => string, resolve: string => string}

type schema
@module("./ContentCatalogSchema.res.js") external catalogSchema: schema = "catalogSchema"
@module("smol-toml") external parseToml: string => unknown = "parse"
@send external parse: (schema, unknown) => catalog = "parse"
@val @scope("Object") external own: (dict<'value>, string) => bool = "hasOwn"
@send external replace: (string, RegExp.t, (string, string) => string) => string = "replace"
@send external replaceText: (string, RegExp.t, string) => string = "replace"

let get = (dictionary, key) => own(dictionary, key) ? dictionary->Dict.get(key) : None
let alternatives = translation =>
  switch translation {
  | Text(value) => [value]
  | Alternatives(values) => values
  }
let first = translation =>
  switch translation {
  | Text(value) => Some(value)
  | Alternatives(values) => values->Array.get(0)
  }

let allLocales = [English, Korean]
let displayLocale = language =>
  language == "ko" || language->String.startsWith("ko-") ? Korean : English
let pick = (catalogs: catalogs, locale) => locale == English ? catalogs.en : catalogs.ko

let read = source => parse(catalogSchema, parseToml(source))
let readCatalogs = (sources: sources): catalogs => {en: read(sources.en), ko: read(sources.ko)}

let expand = (source, lookup) => {
  let expanded = replace(source, /\$t\(([^)]*)\)/g, (_token, raw) => {
    let reference = raw->String.trim
    if !RegExp.test(/^(?:terms|global)\.[^(),]+$/, reference) {
      JsError.throwWithMessage("Invalid term reference: " ++ reference)
    }
    lookup(replaceText(reference, /^terms\./, ""))
  })
  if expanded->String.includes("$t(") {
    JsError.throwWithMessage("Unresolved term reference")
  }
  expanded
}
let resolveTerms = (catalog: catalog) => {
  let resolved = Map.make()
  let visiting = Set.make()
  let rec visit = key =>
    switch resolved->Map.get(key) {
    | Some(value) => value
    | None =>
      if visiting->Set.has(key) {
        let chain =
          visiting->Set.values->Array.fromIterator->Array.concat([key])->Array.join(" -> ")
        JsError.throwWithMessage("Circular term reference: " ++ chain)
      }
      let global =
        key->String.startsWith("global.") ? get(catalog.messages, key)->Option.flatMap(first) : None
      let source = get(catalog.terms, key)->Option.orElse(global)
      switch source {
      | None => JsError.throwWithMessage("Missing term reference: " ++ key)
      | Some(source) =>
        visiting->Set.add(key)->ignore
        let value = expand(source, visit)
        visiting->Set.delete(key)->ignore
        resolved->Map.set(key, value)
        value
      }
    }
  catalog.terms->Dict.keysToArray->Array.forEach(key => visit(key)->ignore)
  {lookup: visit, resolve: source => expand(source, visit)}
}
type api = {read: string => catalog, resolveTerms: catalog => terms}
let contentCatalog: api = {read, resolveTerms}
