type field =
  | @as("abilityId") AbilityId
  | @as("count") Count
  | @as("effectId") EffectId
  | @as("flags") Flags
  | @as("location") Location
  | @as("markerId") MarkerId

type table<'value> = {keys: array<string>, get: string => option<'value>}

external fieldName: field => string = "%identity"

let eventKind = field =>
  switch field {
  | AbilityId => "StartsUsing"
  | Count | EffectId => "GainsEffect"
  | Flags | Location => "MapEffect"
  | MarkerId => "headMarker"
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
    values->Map.set(key, value)
    key
  })
  {
    keys,
    get: key => ZodSchema.safeParse(schema, key).data->Option.flatMap(key => values->Map.get(key)),
  }
}

let buildEffects = entries => {
  if entries->Array.length == 0 {
    JsError.throwWithMessage("A status collector requires at least one effect")
  }
  build(EffectId, entries)
}
