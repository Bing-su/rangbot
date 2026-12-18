module Kdl = TimelineKdl

type compiled = TimelineDocument.compiled
@send external appendNode: (Kdl.node, Kdl.node) => unit = "appendNode"
@set external setEntries: (Kdl.node, array<Kdl.entry>) => unit = "entries"
external boolean: bool => Kdl.value = "%identity"
@val @scope("JSON") external stringify: 'value => string = "stringify"

let referencePrefix = "@logText:"
let text = Kdl.textSchema()
let time = Kdl.numberSchema()
let timelineNameFields = Set.fromArray(["source", "target", "name", "ability", "effect"])
let signalNodes = Set.fromArray([
  "start",
  "wipe",
  "finish",
  "boss-complete",
  "zone-exit",
  "enter",
  "sync",
  "when",
  "until",
  "on",
  "merge-when",
])
let fields = node => Kdl.named(node, "field")->Array.concat(Kdl.named(node, "regex"))
let valueAsText = value => Kdl.safeParse(text, value).data

let expandLogText = (field, resolveText) => {
  let arguments = Kdl.argumentEntries(field)
  switch (arguments->Array.get(0), arguments->Array.get(1)) {
  | (Some(name), Some(entry)) if Kdl.entryValue(name)->valueAsText == Some("line") =>
    Kdl.entryValue(entry)
    ->valueAsText
    ->Option.forEach(reference => {
      if reference->String.startsWith(referencePrefix) {
        if arguments->Array.length > 2 {
          JsError.throwWithMessage(
            "A timeline log text reference must be the only value in its line field",
          )
        }
        let alternatives = resolveText(
          reference->String.slice(~start=referencePrefix->String.length),
        )
        switch alternatives->Array.get(0) {
        | None => JsError.throwWithMessage("Timeline log text has no translations: " ++ reference)
        | Some(first) =>
          // The KDL field specifies whether catalogue values are literal or regex.
          Kdl.setEntryValue(entry, Kdl.string(first))
          alternatives
          ->Array.slice(~start=1)
          ->Array.forEach(text => Kdl.addArgument(field, Kdl.string(text)))
        }
      }
    })
  | _ => ()
  }
}

type nameValues = (array<ContentCatalog.catalog>, string, option<bool>) => option<array<string>>
let nameValues: nameValues = (catalogs, key, literal) => {
  let source = literal->Option.getOr(true) ? TranslationRules.escape(key) : key
  let patterns = catalogs->Array.mapWithIndex((catalog, locale) => {
    let conflicts = CatalogRules.inspectRules(catalog, TranslationRules.Names, [source])
    if conflicts->Array.length > 0 {
      JsError.throwWithMessage(
        "Conflicting name translations in catalog " ++
        Int.toString(locale) ++
        ": " ++
        stringify(conflicts),
      )
    }
    CatalogRules.namePattern(catalog, source)
  })
  let matches = patterns->Array.filterMap(pattern => pattern)
  if matches->Array.length == 0 {
    None
  } else if matches->Array.length != catalogs->Array.length {
    JsError.throwWithMessage("Missing timeline name: " ++ key)
  } else {
    Some(matches->Set.fromArray->Set.values->Array.fromIterator)
  }
}

let addPattern = (node, alias) => Kdl.addArgument(node, Kdl.string(alias))
let caseInsensitive = node => Kdl.setProperty(node, "ignore-case", boolean(true))

let expandNameField = (field, resolveName) => {
  let arguments = Kdl.arguments(field)
  let strings = arguments->Array.filterMap(valueAsText)
  switch strings->Array.get(0) {
  | Some(name)
    if strings->Array.length == arguments->Array.length && timelineNameFields->Set.has(name) =>
    let values = strings->Array.slice(~start=1)
    let literal = Kdl.name(field) == "field"
    let expansions = values->Array.map(value => resolveName(value, literal))
    if expansions->Array.some(Option.isSome) {
      let originals = Kdl.argumentEntries(field)->Array.slice(~start=1)->Set.fromArray
      let aliases = values->Array.mapWithIndex((value, index) => {
        expansions
        ->Array.get(index)
        ->Option.flatMap(value => value)
        ->Option.getOr([literal ? TranslationRules.escape(value) : value])
      })
      let aliases = aliases->Array.flat
      Kdl.rename(field, "regex")
      caseInsensitive(field)
      setEntries(field, field->Kdl.entries->Array.filter(entry => !(originals->Set.has(entry))))
      aliases->Array.forEach(addPattern(field, _))
    }
  | _ => ()
  }
}

let expandNames = (node, resolveName) => {
  let original = fields(node)
  Kdl.propertyEntries(node)->Array.forEach(entry => {
    let name = Kdl.entryName(entry)->Null.toOption
    let value = Kdl.entryValue(entry)->valueAsText
    switch (name, value) {
    | (Some(name), Some(value)) if timelineNameFields->Set.has(name) =>
      resolveName(value, true)->Option.forEach(aliases => {
        let field = Kdl.node("regex")
        caseInsensitive(field)
        addPattern(field, name)
        aliases->Array.forEach(addPattern(field, _))
        // Remove only the translated entry so duplicate conditions still fail validation.
        setEntries(node, node->Kdl.entries->Array.filter(candidate => candidate !== entry))
        appendNode(node, field)
      })
    | _ => ()
    }
  })
  original->Array.forEach(field => expandNameField(field, resolveName))
}

let rec expandNode = (node, resolveText, resolveName) => {
  let explicit =
    Kdl.name(node) == "sync" &&
      Kdl.argumentAt(node, 0)
      ->Option.flatMap(value => Kdl.safeParse(time, value).data)
      ->Option.isSome
  let signal = Kdl.argumentAt(node, explicit ? 1 : 0)->Option.flatMap(valueAsText)
  if signal == Some("GameLog") {
    fields(node)->Array.forEach(field => expandLogText(field, resolveText))
  }
  if signalNodes->Set.has(Kdl.name(node)) {
    expandNames(node, resolveName)
  }
  Kdl.children(node)->Array.forEach(child => expandNode(child, resolveText, resolveName))
}

type resolveLogText = array<ContentCatalog.translations> => string => array<string>
let resolveLogText: resolveLogText = logTexts =>
  key =>
    logTexts
    ->Array.flatMap(catalog => {
      switch ContentCatalog.get(catalog, key) {
      | None => JsError.throwWithMessage("Missing timeline log text: " ++ key)
      | Some(value) => ContentCatalog.alternatives(value)
      }
    })
    ->Set.fromArray
    ->Set.values
    ->Array.fromIterator

type resolve = (string, array<ContentCatalog.catalog>) => compiled
let resolveTimelineTranslations: resolve = (source, catalogs) => {
  let resolveText = resolveLogText(catalogs->Array.map(catalog => catalog.ContentCatalog.logText))
  let literals = Map.make()
  let patterns = Map.make()
  let resolveName = (name, literal) => {
    let cache = literal ? literals : patterns
    if !(cache->Map.has(name)) {
      cache->Map.set(name, nameValues(catalogs, name, Some(literal)))
    }
    cache->Map.get(name)->Option.flatMap(value => value)
  }
  let plan = TimelineCompiler.compile(
    source,
    Some(root => expandNode(root, resolveText, resolveName)),
  )
  TimelineDocument.createCompiled(SourceText(source), plan)
}
