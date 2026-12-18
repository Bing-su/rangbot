module Ast = StaticSource

type draft = {
  ...Ast.location,
  key: string,
  original: string,
  translations: dict<string>,
  variables: array<string>,
}
type messageLocation = {...Ast.location, key: string, original: string}
type diagnostic = {...messageLocation, reason: string}
type extraction = {messages: array<draft>, diagnostics: array<diagnostic>}
type locale = | @as("en") English | @as("ko") Korean
type resource = {messages: dict<string>}
@send external matchAll: (string, RegExp.t) => Iterator.t<RegExp.Result.t> = "matchAll"
@module("smol-toml") external stringify: resource => string = "stringify"
external raw: 'value => unknown = "%identity"
external locale: locale => string = "%identity"

let stringifyValue = ZodSchema.text()
let translations = ZodSchema.record(ZodSchema.text(), ZodSchema.text()->ZodSchema.minText(1))

let convert = message => {
  let rendered =
    message->String.replaceRegExp(/\$\{(?<name>[A-Za-z][A-Za-z0-9_]*)\}/g, "{{$<name>}}")
  rendered->String.includes("${") ? None : Some(rendered)
}

let interpolationVariables = translations =>
  translations
  ->Dict.valuesToArray
  ->Array.flatMap(text =>
    text
    ->matchAll(/\$\{([^}]+)\}/g)
    ->Array.fromIterator
    ->Array.map(result =>
      result->RegExp.Result.matches->Array.get(0)->Option.flatMap(value => value)->Option.getOr("")
    )
  )
  ->Set.fromArray
  ->Set.values
  ->Array.fromIterator

let messageLocation = (key, node): messageLocation => {
  let location = Ast.location(node)
  {path: location.path, line: location.line, key, original: Ast.excerpt(node)}
}
let report = (diagnostics: array<diagnostic>, location: messageLocation, reason) =>
  diagnostics->Array.push({
    path: location.path,
    line: location.line,
    key: location.key,
    original: location.original,
    reason,
  })

let extractMessages = entries => {
  let messages = []
  let diagnostics = []
  entries->Array.forEach((entry: Ast.property) => {
    let value = Ast.node(entry.value)
    let location = messageLocation(entry.name, value)
    switch Ast.inspectValue(value) {
    | Ast.Code({reason}) => report(diagnostics, location, reason)
    | Ast.Literal({value}) =>
      switch ZodSchema.safeParse(translations, value).data {
      | None => report(diagnostics, location, "Expected literal locale strings")
      | Some(translations) =>
        messages->Array.push({
          path: location.path,
          line: location.line,
          key: location.key,
          original: location.original,
          translations,
          variables: interpolationVariables(translations),
        })
        ["en", "ko"]->Array.forEach(locale =>
          switch translations->Dict.get(locale) {
          | None => report(diagnostics, location, "Missing " ++ locale ++ " text")
          | Some(message) if convert(message)->Option.isNone =>
            report(
              diagnostics,
              location,
              "Review " ++ locale ++ " interpolation before catalog use",
            )
          | _ => ()
          }
        )
      }
    }
  })
  {messages, diagnostics}
}

let literalText = property => {
  let value = Ast.node(property.Ast.value)
  switch Ast.inspectValue(value) {
  | Ast.Code(_) => None
  | Ast.Literal({value}) => ZodSchema.safeParse(stringifyValue, raw(value)).data
  }
}

let triggerMessages = (object: Ast.objectLiteral) => {
  let fields = Ast.properties(object)
  let triggerId = fields->Array.find(field => field.Ast.name == "id")->Option.flatMap(literalText)
  let outputs =
    fields
    ->Array.find(field => field.Ast.name == "outputStrings")
    ->Option.map(field => Ast.node(field.Ast.value))
  switch (triggerId, outputs) {
  | (Some(id), Some(outputs)) if Ast.objectLiteral(outputs) =>
    outputs
    ->Ast.asObject
    ->Ast.properties
    ->Array.map((entry: Ast.property): Ast.property => {
      name: id ++ "." ++ entry.name,
      value: entry.value,
    })
    ->extractMessages
  | _ => JsError.throwWithMessage("Trigger id and outputStrings must be literal")
  }
}

let extractTriggerMessages = file => {
  let messages = []
  let diagnostics = []
  file
  ->Ast.objects
  ->Array.forEach(object =>
    Ast.member(object, "outputStrings")->Option.forEach(output => {
      try {
        let extracted = triggerMessages(object)
        extracted.messages->Array.forEach(message => messages->Array.push(message))
        extracted.diagnostics->Array.forEach(diagnostic => diagnostics->Array.push(diagnostic))
      } catch {
      | error => report(diagnostics, messageLocation("outputStrings", output), Ast.errorText(error))
      }
    })
  )
  {messages, diagnostics}
}

let resourceCatalog = (messages, language) => {
  let entries = messages->Array.filterMap(draft =>
    draft.translations
    ->Dict.get(locale(language))
    ->Option.flatMap(convert)
    ->Option.map(text => (draft.key, text))
  )
  stringify({messages: Dict.fromArray(entries)})
}
