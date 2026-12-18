type schema = ZodSchema.t<unknown>
@unboxed
type literal = Text(string) | Number(float) | Flag(bool) | @as(null) Null
type untrusted = unknown
type header = {kind: string}
type projection = {fields: dict<schema>, canonicalIds: array<(string, int)>}
type descriptor = {value: unknown}

@module("zod") @scope("z") external stringSchema: unit => schema = "string"
@send external readString: (schema, option<unknown>) => string = "parse"
@get external options: schema => array<schema> = "options"
@get external fields: schema => dict<schema> = "shape"
@get external tagValue: schema => string = "value"
@val @scope("Object") external copy: (dict<unit>, header) => header = "assign"
@val @scope("Object") external own: ('value, string) => bool = "hasOwn"
@val @scope("Object") external entries: dict<'value> => array<(string, 'value)> = "entries"
@val @scope("Object")
external descriptor: ('data, string) => option<descriptor> = "getOwnPropertyDescriptor"
@val @scope("Object")
external overwrite: (header, string, {..}) => unit = "defineProperty"
external header: 'event => header = "%identity"
external content: header => 'event = "%identity"
external rawLiteral: literal => unknown = "%identity"

let string = stringSchema()
let byKind =
  options(ZodSchema.variant(LogEventCodecs.schema))
  ->Array.concat([ZodSchema.variant(ActionExecutions.executionSchema)])
  ->Array.map(schema => {
    let fields = fields(schema)
    let kind = tagValue(fields->Dict.getUnsafe("kind"))
    let canonicalIds =
      entries(fields)->Array.filterMap(((name, schema)) =>
        LogHexSchema.width(schema)->Option.map(width => (name, width))
      )
    (kind, {fields, canonicalIds})
  })
  ->Map.fromArray

let fieldsOf = kind => byKind->Map.get(kind)->Option.map(entry => entry.fields)

let fieldOf = (kind, key) =>
  kind->fieldsOf->Option.flatMap(fields => own(fields, key) ? fields->Dict.get(key) : None)

let sameLiteral = (schema, observed: untrusted, literal) =>
  if observed === rawLiteral(literal) {
    true
  } else if schema->Option.flatMap(LogHexSchema.width)->Option.isNone {
    false
  } else {
    switch (Type.Classify.classify(observed), Type.Classify.classify(literal)) {
    | (String(left), String(right)) => HexFields.sameHex(left, right)
    | _ => false
    }
  }

let contentEvent = (event: 'event): 'event => {
  let event = header(event)
  let values = copy(Dict.make(), event)
  switch byKind->Map.get(event.kind) {
  | Some(entry) =>
    entry.canonicalIds->Array.forEach(((name, width)) => {
      let raw = descriptor(event, name)->Option.map(descriptor => descriptor.value)
      let value = HexFields.contentHex(readString(string, raw), width)
      overwrite(values, name, {"value": value})
    })
  | None => ()
  }
  content(values)
}
