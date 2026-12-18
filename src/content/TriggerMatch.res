type value = unknown
type t = dict<value>
type textMode = RuleMatcher.textMode
type options = {eventKind: string, id: string, textMode?: textMode}
type matcher = {eventKind: string, match: t, textMode: option<textMode>}
type schema
type textListSchema
type patterns = {patterns: array<array<string>>}

@module("../engine/session/RuleMatcher.res.js") @scope("encounterLogRule")
external schema: schema = "matcherSchema"
@module("es-toolkit") external omit: (t, array<string>) => t = "omit"
@module("zod") @scope("z") external stringSchema: unit => textListSchema = "string"
@module("zod") @scope("z") external array: textListSchema => textListSchema = "array"
@send external parseMatcher: (schema, matcher) => matcher = "parse"
@send external readStrings: (textListSchema, array<option<value>>) => array<string> = "parse"
@val @scope("Object") external merge: (t, t, t) => t = "assign"
@val @scope("Object") external own: ('value, string) => bool = "hasOwn"
@val @scope("Object") external entries: t => array<(string, option<value>)> = "entries"
@val @scope("Array") external isArray: 'value => bool = "isArray"
@get external readPatterns: value => option<array<array<string>>> = "patterns"
external alternativesArray: value => array<option<value>> = "%identity"
external aValue: 'value => value = "%identity"

let alternatives = value =>
  switch value {
  | Some(value) if isArray(value) => alternativesArray(value)
  | _ => [value]
  }

let normalize = (input, eventKind, textMode) => {
  let phase = input->Dict.get("phase")
  let fields = omit(input, ["phase"])
  let normalized = parseMatcher(schema, {eventKind, match: fields, textMode}).match
  phase->Option.forEach(phase => normalized->Dict.set("phase", phase))
  normalized
}

let scalarString = value =>
  switch Type.Classify.classify(value) {
  | String(text) => Some(text)
  | _ => None
  }

let intersect = (left, right, ignoreCase, mode) => {
  let equal = () => left === right ? left : None
  switch (left->Option.flatMap(scalarString), right->Option.flatMap(scalarString), mode) {
  | (Some(first), Some(second), _) if ignoreCase =>
    String.toUpperCase(first) == String.toUpperCase(second) ? left : None
  | (Some(first), Some(second), Some(RuleMatcher.Prefix)) =>
    if first->String.startsWith(second) {
      left
    } else if second->String.startsWith(first) {
      right
    } else {
      None
    }
  | (Some(first), Some(second), Some(RuleMatcher.Suffix)) =>
    if first->String.endsWith(second) {
      left
    } else if second->String.endsWith(first) {
      right
    } else {
      None
    }
  | _ => equal()
  }
}

let strings = array(stringSchema())
let literalPatterns = value => [
  readStrings(strings, alternatives(value))->Array.map(TranslationRules.escape),
]

let patternGroups = value =>
  value->Option.flatMap(value =>
    switch Type.Classify.classify(value) {
    | Object(_) => readPatterns(value)
    | _ => None
    }
  )

let matching = (field, value, other, id, mode) => {
  let ignoreCase = field == "code" && mode->Option.isSome
  let mode = field == "text" ? mode : None
  let other = alternatives(other)
  let intersection =
    alternatives(value)->Array.flatMap(left =>
      other->Array.filterMap(right => intersect(left, right, ignoreCase, mode))
    )
  if intersection->Array.length == 0 {
    JsError.throwWithMessage("Disjoint match field " ++ field ++ " in trigger " ++ id)
  }
  aValue(intersection)
}

let patternsOrLiteral = (groups, value) =>
  switch groups {
  | Some(groups) => groups
  | None => literalPatterns(value)
  }

let combined = (field, left, right, id, mode) => {
  if field == "phase" {
    matching(field, left, right, id, mode)
  } else {
    switch (patternGroups(left), patternGroups(right)) {
    | (None, None) => matching(field, left, right, id, mode)
    | (leftGroups, rightGroups) =>
      let patterns =
        patternsOrLiteral(leftGroups, left)->Array.concat(patternsOrLiteral(rightGroups, right))
      aValue(({patterns: patterns}: patterns))
    }
  }
}

// Normalize each filter independently so intersection cannot conceal an invalid authored field.
let combine = (common, specific, options: options) => {
  let common = normalize(common, options.eventKind, options.textMode)
  let specific = normalize(specific, options.eventKind, options.textMode)
  let result = merge(Dict.make(), common, specific)
  entries(common)->Array.forEach(((field, value)) => {
    if own(specific, field) {
      result->Dict.set(
        field,
        combined(field, value, specific->Dict.get(field), options.id, options.textMode),
      )
    }
  })
  result
}

type api = {combine: (t, t, options) => t}
let triggerMatch: api = {combine: combine}
