type field =
  | @as("abilityId") AbilityId
  | @as("count") Count
  | @as("effectId") EffectId
  | @as("flags") Flags
  | @as("location") Location
  | @as("markerId") MarkerId
  | @as("id") TetherId

// Map.get uses undefined for a missing key. Unit and None are valid mapped values.
type entry<'value> = {value: 'value}
type table<'value> = {keys: array<string>, get: string => option<'value>, require: string => 'value}

external fieldName: field => string = "%identity"

let eventKind = field =>
  switch field {
  | AbilityId => "StartsUsing"
  | Count | EffectId => "GainsEffect"
  | Flags | Location => "MapEffect"
  | MarkerId => "headMarker"
  | TetherId => "Tether"
  }

let build = (field, entries) => {
  if entries->Array.length == 0 {
    JsError.throwWithMessage("A match table requires at least one entry")
  }
  let name = fieldName(field)
  let schema: ZodSchema.t<string> = switch LogFields.fieldOf(eventKind(field), name) {
  | Some(schema) => ZodSchema.variant(LogHexSchema.literal(schema))
  | None => JsError.throwWithMessage("Unknown matchTable field: " ++ name)
  }
  let values = Map.make()
  let parsed = entries->Array.map(((key, value)) => (ZodSchema.parse(schema, key), value))
  let keys = parsed->Array.map(((key, value)) => {
    if values->Map.has(key) {
      JsError.throwWithMessage("Duplicate " ++ name ++ " in matchTable: " ++ key)
    }
    values->Map.set(key, {value: value})
    key
  })
  let get = key =>
    ZodSchema.safeParse(schema, key).data
    ->Option.flatMap(key => values->Map.get(key))
    ->Option.map(entry => entry.value)
  let require = key =>
    switch get(key) {
    | Some(value) => value
    | None =>
      JsError.throwWithMessage(
        "Unmatched " ++ eventKind(field) ++ "." ++ name ++ " in matchTable: " ++ key,
      )
    }
  {keys, get, require}
}

let buildEffects = entries => {
  if entries->Array.length == 0 {
    JsError.throwWithMessage("A status collector requires at least one effect")
  }
  build(EffectId, entries)
}
