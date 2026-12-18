type hash = {sha256: string}
@unboxed
type textOrHash = SourceText(string) | SavedHash(hash)

type compiled = {source: textOrHash, plan: TimelineCompiler.plan}

@unboxed
type source = Text(string) | Compiled(compiled)

type brand
@new external createBrand: unit => brand = "WeakSet"
@send external register: (brand, compiled) => unit = "add"
@send external has: (brand, 'value) => bool = "has"
@module("immer") external freeze: ('value, ~deep: bool=?) => 'value = "freeze"
@val @scope("Object") external freezeCompiled: compiled => compiled = "freeze"
external compiledValue: 'value => compiled = "%identity"
external sourceValue: 'value => source = "%identity"
external asPlan: TimelineCompiler.plan => TimelinePlan.timeline = "%identity"

let compiledDocuments = createBrand()

let createCompiled = (source, plan) => {
  let compiled = freezeCompiled({source: freeze(source), plan: freeze(plan, ~deep=true)})
  compiledDocuments->register(compiled)
  compiled
}

let isCompiled = (value: unknown) => compiledDocuments->has(value)

let checkedSource = (input: source) =>
  if compiledDocuments->has(input) {
    compiledValue(input).source
  } else {
    let text = ZodSchema.parse(ZodSchema.text(), input)
    SourceText(text)
  }

let compile = (text, transform) => TimelineCompiler.compile(text, transform)
let readPlan = (input: source) =>
  if compiledDocuments->has(input) {
    compiledValue(input).plan
  } else {
    let text = ZodSchema.parse(ZodSchema.text(), input)
    compile(text, None)
  }

let read = input => asPlan(readPlan(input))

let hashSchema: ZodSchema.t<hash> = ZodSchema.object({"sha256": ZodSchema.text()})
let sourceForHash = input =>
  switch checkedSource(input) {
  | SavedHash(hash) => SavedHash(ZodSchema.parse(hashSchema, hash))
  | SourceText(_) as source => source
  }

let unchecked = [
  "Static signal collisions outside same-prerequisite literal options, and simultaneous loop bodies",
  "Observation-dependent bounds, transitions, clocks and occurrence execution",
  "ACT signal availability and ECMAScript regex equivalence with btimeline's regress engine",
]

type documentApi = {
  compile: (string, option<TimelineKdl.node => unit>) => TimelineCompiler.plan,
  read: source => TimelineCompiler.plan,
  unchecked: array<string>,
}

let timelineDocument: documentApi = {compile, read: readPlan, unchecked}
