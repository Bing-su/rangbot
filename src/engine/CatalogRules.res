module Catalog = ContentCatalog
module Rules = TranslationRules

type resources = {en: Catalog.dictionary, ko: Catalog.dictionary}
type job = {id: float, name: string}
type jobs = {rows: array<job>}
type cache<'key, 'value>
type prepared = {
  names: array<Rules.rule>,
  timeline: array<Rules.rule>,
  terms: Catalog.terms,
  timelineTemplates: Map.t<string, Rules.result>,
}
@module("../resources/ffxiv/game-data/jobs/global-en.json") external english: jobs = "default"
@module("../resources/ffxiv/game-data/jobs/kr-ko.json") external korean: jobs = "default"
@new external weakMap: unit => cache<'key, 'value> = "WeakMap"
@send external read: (cache<'key, 'value>, 'key) => option<'value> = "get"
@send external write: (cache<'key, 'value>, 'key, 'value) => unit = "set"
@send external replace: (string, RegExp.t, (string, string) => string) => string = "replace"
@val @scope("Object") external entries: dict<'value> => array<(string, 'value)> = "entries"
@val @scope("Object") external fromEntries: array<(string, 'value)> => dict<'value> = "fromEntries"
@val @scope("Object")
external merge: (dict<unit>, dict<'value>, dict<'value>) => dict<'value> = "assign"
@val external numberText: float => string = "String"

let jobLabels = (jobs: jobs) =>
  jobs.rows
  ->Array.filterMap(job => job.name == "" ? None : Some(("job." ++ numberText(job.id), job.name)))
  ->fromEntries
let jobLabelCatalogs = {en: jobLabels(english), ko: jobLabels(korean)}
let jobsFor = locale => locale == Catalog.English ? jobLabelCatalogs.en : jobLabelCatalogs.ko
let hasJobLabel = id => Catalog.own(jobLabelCatalogs.en, "job." ++ numberText(id))

let prepare = (catalog: Catalog.catalog) => {
  let terms = Catalog.resolveTerms(catalog)
  {
    terms,
    names: Rules.prepare(entries(catalog.names), Rules.Names, Some(terms.resolve)),
    timeline: Rules.prepare(entries(catalog.timeline), Rules.Timeline, Some(terms.resolve)),
    timelineTemplates: Map.make(),
  }
}

let prepared = weakMap()
let catalogRules = catalog =>
  switch read(prepared, catalog) {
  | Some(rules) => rules
  | None =>
    let rules = prepare(catalog)
    write(prepared, catalog, rules)
    rules
  }
let namePattern = (catalog, source) => {
  let result = Rules.replace(source, catalogRules(catalog).names)
  if result.matched {
    Rules.wholePattern(result.text)->ignore
    Some(result.text)
  } else {
    None
  }
}
let expandMessageTerms = (catalog: Catalog.catalog, message) =>
  replace(message, /\$t\(\s*(terms\.[^(),]+|global\.[^(),]+)\s*\)/g, (reference, key) => {
    if key->String.startsWith("global.") && !Catalog.own(catalog.terms, key->String.trim) {
      reference
    } else {
      catalogRules(catalog).terms.resolve(reference)
    }
  })
let displayDictionary = dictionary =>
  dictionary
  ->entries
  ->Array.filterMap(((key, value)) => value->Catalog.first->Option.map(first => (key, first)))
  ->fromEntries
let displayMessages = (catalog: Catalog.catalog) =>
  catalog.messages
  ->displayDictionary
  ->entries
  ->Array.map(((key, message)) => (key, expandMessageTerms(catalog, message)))
  ->fromEntries
let messagesFor = (locale, catalog) => merge(Dict.make(), jobsFor(locale), displayMessages(catalog))

let timelineText = (catalog, source) => Rules.replace(source, catalogRules(catalog).timeline)
let timelineTemplate = (catalog, source) => {
  let prepared = catalogRules(catalog)
  switch prepared.timelineTemplates->Map.get(source) {
  | Some(template) => template
  | None =>
    let template = Rules.replace(source, prepared.timeline)
    prepared.timelineTemplates->Map.set(source, template)
    template
  }
}
let inspectRules = (catalog, section, inputs) => {
  let rules = catalogRules(catalog)
  Rules.inspect(inputs, section == Rules.Names ? rules.names : rules.timeline)
}
