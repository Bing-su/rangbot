module Events = LogEventTypes

@send external strictlyEqual: (Vitest.matcher, 'expected) => unit = "toStrictEqual"
@get external negated: Vitest.matcher => Vitest.matcher = "not"
@send external hasProperty: (Vitest.matcher, string) => unit = "toHaveProperty"
@val @scope("Object") external frozen: 'value => bool = "isFrozen"
@val @scope("Reflect") external set: ('target, string, 'value) => bool = "set"
external raw: 'value => unknown = "%identity"

let parse = (line): Events.parsed => LogInput.read(line).parsed
let event = line =>
  switch parse(line) {
  | Event({event}) => event
  | _ => JsError.throwWithMessage("Expected a parsed event: " ++ line)
  }

let equal = (actual, expected) => actual->Vitest.expect->Vitest.equal(expected)
let matches = (line, expected) => parse(line)->Vitest.expect->Vitest.matches(expected)
let invalid = line => equal(parse(line), Events.Invalid({}))
let examples = (name, cases, check) =>
  cases->Array.forEachWithIndex((value, index) =>
    Vitest.verify(name ++ " (" ++ Int.toString(index + 1) ++ ")", () => check(value))
  )

module Check = {
  type generator<'value>
  type property
  @module("fast-check")
  external integer: {"min": float, "max": float} => generator<float> = "integer"
  @module("fast-check") @variadic
  external constants: array<'value> => generator<'value> = "constantFrom"
  @module("fast-check")
  external array: (generator<'value>, 'options) => generator<array<'value>> = "array"
  @module("fast-check")
  external unique: (generator<'value>, 'options) => generator<array<'value>> = "uniqueArray"
  @send
  external map: (generator<'value>, 'value => 'next) => generator<'next> = "map"
  @module("fast-check")
  external property: (generator<'value>, 'value => unit) => property = "property"
  @module("fast-check")
  external twoArguments: (generator<'a>, generator<'b>, ('a, 'b) => unit) => property = "property"
  @module("fast-check")
  external verify: (property, 'options) => unit = "assert"
  @send external hex: (float, @as(16) _) => string = "toString"
}
