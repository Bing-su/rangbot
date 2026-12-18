open ZodSchema
open GaugeLayouts

type capture = {
  @as("GaugeLayout") layout?: string,
  @as("Job") job: int,
  @as("RawData") bytes: array<int>,
}
@unboxed
type value = Number(int) | FlagValue(bool) | RawBytes(array<int>)
type event = {
  @as("GaugeLayout") layout: string,
  @as("Job") job: int,
  @as("RawData") bytes: array<int>,
  name: string,
  fields: dict<value>,
}
type missing =
  | @as("unidentified-layout") UnidentifiedLayout
  | @as("unsupported-job") UnsupportedJob
  | @as("truncated") Truncated
@tag("kind")
type reading =
  | @as("event") Decoded({event: event})
  | @as("unavailable") Unavailable({reason: missing, requiredBytes?: int})
@tag("kind")
type result =
  | @as("invalid") Invalid({reason: string})
  | ...reading
type error = {message: string}
type validation = {data: option<capture>, error: option<error>}
type compiled = {definition: definition, fields: array<(string, field)>, requiredBytes: int}
type api = {
  decode: capture => reading,
  definitions: array<definition>,
  layout: string,
  maximumBytes: int,
  parse: unknown => result,
}

@send external validate: (t<capture>, unknown) => validation = "safeParse"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
external asResult: reading => result = "%identity"

let layout = "FFXIVClientStructs:b69073ae2d789527fc1b9a78aa7aa590e0f299dc"
let maximumBytes = 0x48
let byte = integer()->minInt(0)->maxInt(255)
let schema: t<capture> = object({
  "GaugeLayout": text()->optional,
  "Job": byte,
  "RawData": byte->array->maxItems(maximumBytes)->readonly,
})

let endOffset = field =>
  switch field {
  | Unsigned16(offset) | Signed16(offset) | Bits16(offset, _, _) => offset + 2
  | Bytes(offset, length) => offset + length
  | Unsigned8(offset) | Signed8(offset) | Bits8(offset, _, _) | Flag(offset, _) => offset + 1
  }

let byJob =
  definitions
  ->Array.map(definition => {
    let fields = definition.fields->Dict.toArray
    let requiredBytes = fields->Array.reduce(8, (size, (_, field)) => max(size, endOffset(field)))
    (definition.job, {definition, fields, requiredBytes})
  })
  ->Map.fromArray

let bits = (word, offset, width) =>
  UnsignedBits.unsignedBits(Int.toFloat(word), Int.toFloat(offset), Int.toFloat(width))->Float.toInt
let read = (view, field) =>
  switch field {
  | Unsigned8(offset) => Number(view->DataView.getUint8(offset))
  | Signed8(offset) => Number(view->DataView.getInt8(offset))
  | Unsigned16(offset) => Number(view->DataView.getUint16(offset, ~littleEndian=true))
  | Signed16(offset) => Number(view->DataView.getInt16(offset, ~littleEndian=true))
  | Flag(offset, bit) => FlagValue(bits(view->DataView.getUint8(offset), bit, 1) == 1)
  | Bits8(offset, start, width) => Number(bits(view->DataView.getUint8(offset), start, width))
  | Bits16(offset, start, width) =>
    Number(bits(view->DataView.getUint16(offset, ~littleEndian=true), start, width))
  | Bytes(offset, length) =>
    RawBytes(
      Array.fromInitializer(~length, index => view->DataView.getUint8(offset + index))->freeze,
    )
  }

// Public properties from the pinned layout are derived without changing the raw flags and bytes.
let addDerived = (fields, name, view) =>
  switch name {
  | "BlackMage" =>
    let stance = view->DataView.getInt8(2)
    fields->Dict.set("AstralStacks", Number(max(stance, 0)))
    fields->Dict.set("UmbralStacks", Number(max(-stance, 0)))
  | "Sage" => fields->Dict.set("EukrasiaActive", FlagValue(view->DataView.getUint8(4) > 0))
  | "Dancer" =>
    let index = view->DataView.getUint8(6)
    let step = index < 4 ? view->DataView.getUint8(2 + index) : 0
    fields->Dict.set("CurrentStep", Number(step))
  | "Pictomancer" =>
    let canvas = view->DataView.getUint8(3)
    let creature = view->DataView.getUint8(4)
    fields->Dict.set("CreatureMotifDrawn", FlagValue(bits(canvas, 0, 4) != 0))
    fields->Dict.set("LandscapeMotifDrawn", FlagValue(bits(canvas, 5, 1) != 0))
    fields->Dict.set("MadeenPortraitReady", FlagValue(bits(creature, 5, 1) != 0))
    fields->Dict.set("MooglePortraitReady", FlagValue(bits(creature, 4, 1) != 0))
    fields->Dict.set("WeaponMotifDrawn", FlagValue(bits(canvas, 4, 1) != 0))
  | _ => ()
  }

// The overlay parser validates the capture with the same schema before decoding.
let decode = (capture: capture): reading =>
  if capture.layout != Some(layout) {
    Unavailable({reason: UnidentifiedLayout})
  } else {
    switch byJob->Map.get(capture.job) {
    | None => Unavailable({reason: UnsupportedJob})
    | Some(gauge) if capture.bytes->Array.length < gauge.requiredBytes =>
      Unavailable({reason: Truncated, requiredBytes: gauge.requiredBytes})
    | Some(gauge) =>
      let {name, job} = gauge.definition
      let view = capture.bytes->Uint8Array.fromArray->TypedArray.buffer->DataView.fromBuffer
      let fields =
        gauge.fields->Array.map(((name, field)) => (name, read(view, field)))->Dict.fromArray
      addDerived(fields, name, view)
      Decoded({event: freeze({layout, job, bytes: capture.bytes, name, fields: freeze(fields)})})
    }
  }

let parse = value =>
  switch validate(schema, value) {
  | {data: Some(capture)} => asResult(decode(capture))
  | {error: Some(error)} => Invalid({reason: error.message})
  | _ => Invalid({reason: "Invalid gauge payload"})
  }

let jobGauge: api = {decode, definitions, layout, maximumBytes, parse}
