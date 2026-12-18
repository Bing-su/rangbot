type untrusted
type object = Type.Classify.object
type jsonPosition = {source?: string}
type header = {@as("type") eventType: string}

type event = {
  @as("type") eventType: string,
  rawLine?: string,
  zoneID?: float,
  zoneName?: Nullable.t<string>,
  inACTCombat?: bool,
  inGameCombat?: bool,
  charID?: float,
  charName?: Nullable.t<string>,
}
@tag("kind")
type result =
  | @as("event") Event({event: event})
  | @as("ignored") Ignored({reason?: string})
  | @as("invalid") Invalid({reason: string})
type schema<'value>
type error = {message: string}
type validation<'value> = {data: option<'value>, error?: error}
type weakSet
type visit = Enter(untrusted) | Exit(object)

type make = (schema<event>, schema<header>, Set.t<string>) => untrusted => result

@val @scope("JSON")
external decode: (string, (string, untrusted, option<jsonPosition>) => untrusted) => untrusted =
  "parse"
@val @scope("Number") external integer: untrusted => bool = "isInteger"
@val @scope("Number") external safeInteger: untrusted => bool = "isSafeInteger"
@val @scope("Object") external hasOwn: (object, string) => bool = "hasOwn"
@val @scope("Object") external values: object => array<untrusted> = "values"
@new external weakSet: unit => weakSet = "WeakSet"
@send external has: (weakSet, object) => bool = "has"
@send external add: (weakSet, object) => unit = "add"
@send external remove: (weakSet, object) => unit = "delete"
@send external safeParse: (schema<'value>, untrusted) => validation<'value> = "safeParse"
external fromString: string => untrusted = "%identity"
external rawHeader: header => untrusted = "%identity"

let unsupportedStructure = input => {
  let pending = [Enter(input)]
  let seen = weakSet()
  let active = weakSet()
  let unsupported = ref(false)
  while !unsupported.contents && pending->Array.length > 0 {
    switch pending->Array.pop {
    | Some(Exit(value)) => active->remove(value)
    | Some(Enter(value)) =>
      switch Type.Classify.classify(value) {
      | Object(value) =>
        if active->has(value) || hasOwn(value, "__proto__") {
          // The schema drops __proto__, so reject inputs that could not be preserved.
          unsupported := true
        } else if !(seen->has(value)) {
          seen->add(value)
          active->add(value)
          pending->Array.push(Exit(value))
          values(value)->Array.forEach(child => pending->Array.push(Enter(child)))
        }
      | _ => ()
      }
    | None => ()
    }
  }
  unsupported.contents
}

// Preserve unsafe integral tokens as decimal strings. Explicit scientific notation stays numeric.
let exactInteger = (_key, value, position) => {
  if integer(value) && !safeInteger(value) {
    switch position->Option.flatMap(position => position.source) {
    | Some(source) if /^-?\d+$/->RegExp.test(source) => fromString(source)
    | Some(_) => value
    | None =>
      JsError.throwWithMessage(
        "Cannot preserve unsafe integer precision from this JSON representation",
      )
    }
  } else {
    value
  }
}

let inputValue = input =>
  switch Type.Classify.classify(input) {
  | String(line) =>
    try Ok(decode(line, exactInteger)) catch {
    | _ => Error("Invalid JSON or unavailable integer precision")
    }
  | _ => Ok(input)
  }

let createParser: make = (schema, envelope, supported) =>
  input =>
    switch inputValue(input) {
    | Error(reason) => Invalid({reason: reason})
    | Ok(input) =>
      switch safeParse(envelope, input).data {
      | None => Invalid({reason: "Missing event type"})
      | Some(header) if !(supported->Set.has(header.eventType)) => Ignored({})
      | Some(header) if unsupportedStructure(rawHeader(header)) =>
        Invalid({reason: "Cyclic payload or unsupported __proto__ key"})
      | Some(_) =>
        try {
          let parsed = safeParse(schema, input)
          switch (parsed.data, parsed.error) {
          | (Some(event), _) => Event({event: event})
          | (_, Some(error)) => Invalid({reason: error.message})
          | _ => Invalid({reason: "Cyclic or unsupported payload structure"})
          }
        } catch {
        | _ => Invalid({reason: "Cyclic or unsupported payload structure"})
        }
      }
    }

let signed64Text = value => {
  if /^-?\d+$/->RegExp.test(value) {
    let decoded = BigInt.fromStringOrThrow(value)
    decoded >= -9223372036854775808n && decoded <= 9223372036854775807n
  } else {
    false
  }
}
