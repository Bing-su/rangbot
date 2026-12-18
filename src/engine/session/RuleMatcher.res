type schema<'value> = ZodSchema.t<'value>
type value = unknown
type patternGroups = {patterns: array<array<string>>}
type event = LogInput.event
type descriptor = {value: value}
type issue = {code: string, message: string, path?: array<string>}
type issues
type validated<'value> = {data: option<'value>}

type textMode = ChatRuleCodecs.mode =
  | @as("exact") Exact
  | @as("prefix") Prefix
  | @as("suffix") Suffix
type matcher = {
  eventKind: string,
  textMode: textMode,
  match: dict<value>,
}
type weakMap

@module("zod") @scope("z") external string: unit => schema<string> = "string"
@module("zod") @scope("z") external number: unit => schema<float> = "number"
@module("zod") @scope("z") external boolean: unit => schema<bool> = "boolean"
@module("zod") @scope("z") external nullSchema: unit => schema<Null.t<unit>> = "null"
@module("zod") @scope("z") external union: array<schema<value>> => schema<value> = "union"
@module("zod") @scope("z") external array: schema<'value> => schema<array<'value>> = "array"
@module("zod") @scope("z")
external record: (schema<string>, schema<'value>) => schema<dict<'value>> = "record"
@module("zod") @scope("z") external strict: 'shape => schema<'value> = "strictObject"
@module("zod") @scope("z") external never: value = "NEVER"
let mode = ChatRuleCodecs.chatTextMode
external asMatcherSchema: LogFields.schema => schema<value> = "%identity"
let hexLiteral = field => asMatcherSchema(LogHexSchema.literal(field))
@send external finite: schema<float> => schema<float> = "finite"
@send external nonempty: schema<'value> => schema<'value> = "nonempty"
@send external default: (schema<'value>, 'value) => schema<'value> = "default"
@send
external transform: (schema<'value>, ('value, issues) => 'output) => schema<'output> = "transform"
@send external refine: (schema<'value>, ('value, issues) => unit) => schema<'value> = "superRefine"
@send external pipe: (schema<'value>, schema<'output>) => schema<'output> = "pipe"
@send external safeParse: (schema<'value>, 'input) => validated<'value> = "safeParse"
@send external parse: (schema<'value>, 'input) => 'value = "parse"
@send external report: (issues, issue) => unit = "addIssue"
@new external cache: unit => weakMap = "WeakMap"
@send external cached: (weakMap, patternGroups) => option<array<array<RegExp.t>>> = "get"
@send external remember: (weakMap, patternGroups, array<array<RegExp.t>>) => unit = "set"
@val @scope("Object") external own: ('value, string) => bool = "hasOwn"
@val @scope("Object")
external descriptor: (event, string) => option<descriptor> = "getOwnPropertyDescriptor"
@val @scope("Object") external entries: dict<'value> => array<(string, 'value)> = "entries"
@val @scope("Array") external isArray: value => bool = "isArray"
@get external code: event => string = "code"
@get external text: event => string = "text"
external choice: schema<'value> => schema<value> = "%identity"
external values: value => array<value> = "%identity"
external patterns: value => patternGroups = "%identity"
external unsafeCandidate: option<value> => LogFields.untrusted = "%identity"
external scalarLiteral: value => LogFields.literal = "%identity"
external rejected: value => matcher = "%identity"

let alternatives = value => isArray(value) ? values(value) : [value]
let scalarString = value =>
  switch Type.Classify.classify(value) {
  | String(value) => Some(value)
  | _ => None
  }
let groups = value =>
  switch Type.Classify.classify(value) {
  | Object(_) if !isArray(value) => Some(patterns(value))
  | _ => None
  }

let nameFields = Set.fromArray(["source", "target", "name", "ability", "effect"])
let scalar = union([
  choice(string()),
  choice(number()->finite),
  choice(boolean()),
  choice(nullSchema()),
])
let patternGroups: schema<patternGroups> = strict({
  "patterns": string()->nonempty->array->nonempty->array->nonempty,
})
let patternGroups = patternGroups->refine((value, issues) => {
  value.patterns->Array.forEach(group =>
    group->Array.forEach(
      source => {
        try {
          TranslationRules.wholePattern(source)->ignore
        } catch {
        | _ => issues->report({code: "custom", message: "Invalid name match pattern"})
        }
      },
    )
  )
})

let normalize = (field, value) =>
  switch groups(value) {
  | Some(_) => Some(value)
  | None =>
    let literal = hexLiteral(field)->pipe(scalar)
    let validator = isArray(value) ? choice(array(literal)) : literal
    safeParse(validator, value).data
  }

let fieldsMatchSchema: schema<matcher> = strict({
  "eventKind": string(),
  "textMode": mode->default(Exact),
  "match": record(
    string(),
    union([scalar, choice(array(scalar)->nonempty), choice(patternGroups)]),
  )->default(Dict.make()),
})

let matcherSchema = fieldsMatchSchema->transform((matcher, issues) => {
  let {eventKind, match, textMode} = matcher
  if textMode != Exact && eventKind != "gameLog" {
    issues->report({
      code: "custom",
      message: "Prefix and suffix matching require GameLog",
      path: ["textMode"],
    })
  }
  switch LogFields.fieldsOf(eventKind) {
  | None =>
    issues->report({code: "custom", message: "Unknown log event kind", path: ["eventKind"]})
    rejected(never)
  | Some(fields) =>
    let normalized = Dict.make()
    entries(match)->Array.forEach(((key, value)) => {
      let field =
        own(fields, key) &&
        key != "kind" &&
        (groups(value)->Option.isNone || nameFields->Set.has(key))
          ? fields->Dict.get(key)
          : None
      switch field->Option.flatMap(field => normalize(field, value)) {
      | Some(value) => normalized->Dict.set(key, value)
      | None =>
        issues->report({
          code: "custom",
          message: "Invalid log match field or value",
          path: ["match", key],
        })
      }
    })
    {eventKind, textMode, match: normalized}
  }
})

let chatSubscriptions = (matcher: matcher) =>
  if matcher.eventKind != "gameLog" {
    []
  } else {
    // The host subscribes to the same bounded text alternatives used in replay.
    switch (matcher.match->Dict.get("code"), matcher.match->Dict.get("text")) {
    | (Some(code), Some(lines)) =>
      alternatives(code)->Array.flatMap(code =>
        alternatives(lines)->Array.map(line => {
          let rule = parse(
            ChatRuleCodecs.chatRuleSchema,
            {"code": code, "mode": matcher.textMode, "text": line},
          )
          ChatRuleCodecs.forHost(rule)
        })
      )
    | _ => JsError.throwWithMessage("GameLog rules require code and bounded text alternatives")
    }
  }

let compiled = cache()
let matchesPatterns = (groups, text) => {
  let patterns = switch compiled->cached(groups) {
  | Some(patterns) => patterns
  | None =>
    let patterns =
      groups.patterns->Array.map(group => group->Array.map(TranslationRules.wholePattern))
    compiled->remember(groups, patterns)
    patterns
  }
  patterns->Array.every(group => group->Array.some(pattern => pattern->RegExp.test(text)))
}

let matches = (event: event, matcher: matcher) =>
  event.kind == matcher.eventKind &&
    entries(matcher.match)->Array.every(((key, value)) => {
      let candidate = descriptor(event, key)->Option.map(descriptor => descriptor.value)
      switch groups(value) {
      | Some(groups) =>
        candidate->Option.flatMap(scalarString)->Option.mapOr(false, matchesPatterns(groups, _))
      | None =>
        let field = LogFields.fieldOf(event.kind, key)
        alternatives(value)->Array.some(item => {
          let literal = () =>
            LogFields.sameLiteral(field, unsafeCandidate(candidate), scalarLiteral(item))
          let chat = event.kind == "gameLog" ? scalarString(item) : None
          switch (key, chat, matcher.textMode) {
          | ("code", Some(term), _) => String.toUpperCase(code(event)) == String.toUpperCase(term)
          | ("text", Some(term), Prefix) => text(event)->String.startsWith(term)
          | ("text", Some(term), Suffix) => text(event)->String.endsWith(term)
          | _ => literal()
          }
        })
      }
    })

external executionEvent: ActionExecutions.execution => event = "%identity"
let matchingEvent = (log, execution, matcher: matcher) =>
  (matcher.eventKind == "ActionExecution" ? execution : log)->Option.filter(event =>
    matches(event, matcher)
  )

type api = {
  matcherSchema: schema<matcher>,
  chatSubscriptions: matcher => array<TimelineSubscription.chatRule>,
  matches: (event, matcher) => bool,
  matchingEvent: (option<event>, option<event>, matcher) => option<event>,
}
let encounterLogRule: api = {chatSubscriptions, matcherSchema, matches, matchingEvent}
