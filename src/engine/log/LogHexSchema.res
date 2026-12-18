open ZodSchema

type widths
@new external create: unit => widths = "WeakMap"
@send external set: (widths, t<'value>, int) => unit = "set"
@send external get: (widths, t<'value>) => option<int> = "get"
@module("zod") @scope("z")
external preprocess: (unknown => unknown, t<'value>) => t<'value> = "preprocess"
external unknownValue: 'value => unknown = "%identity"

let widths = create()
let hexString = text()->matchText(HexFields.hexDigits)

// Matcher IDs are interpreted using the same widths as their validated log fields.
let field = (schema, width) => {
  set(widths, schema, width)
  schema
}

let width = schema => get(widths, schema)

let literal = schema =>
  switch width(schema) {
  | None => schema
  | Some(width) => preprocess(value =>
      switch safeParse(hexString, value).data {
      | Some(text) => unknownValue(HexFields.contentHex(text, width))
      | None => value
      }
    , schema)
  }
