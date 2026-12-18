module Capture = CaptureDocument

type selection = | @as(8) Eight | @as(16) Sixteen | @as(24) TwentyFour | @as(32) ThirtyTwo
type header = {
  @as("format_version") version: int,
  kind: string,
  source: Capture.source,
  opcode: int,
}
type evidence = {@as("elapsed_ms") time: float, @as("payload_bytes") size: int}
type mapEffect = {...evidence, instance: Null.t<float>, flags: Null.t<float>, location: Null.t<int>}
type mapReport = {...header, @as("minimum_bytes") minimum: int, packets: array<mapEffect>}
type castFields = {
  action: int,
  @as("heading_hex") headingHex: string,
  @as("packed_rad") packedRadians: float,
  @as("float_rad") floatRadians: Null.t<float>,
  x: float,
  y: float,
  z: float,
}
type cast = {...evidence, fields: Null.t<castFields>}
type castReport = {...header, @as("minimum_bytes") minimum: int, packets: array<cast>}
type extraAbility = {
  ...evidence,
  @as("captured_bytes") capturedBytes: int,
  @as("window_hex") window: Null.t<string>,
  @as("x_candidate") x: Null.t<float>,
  @as("y_candidate") y: Null.t<float>,
  @as("z_candidate") z: Null.t<float>,
}
type extraReport = {
  ...header,
  slots: selection,
  @as("payload_offset") payloadOffset: int,
  @as("reader_minimum_bytes") readerMinimum: int,
  @as("producer_bytes") producerBytes: int,
  packets: array<extraAbility>,
}

let slotSchema = ZodSchema.literals([Eight, Sixteen, TwentyFour, ThirtyTwo])
external slotCount: selection => int = "%identity"

let matching = (captures: Capture.captured, opcode) =>
  captures.packets->Array.filter((packet: Capture.wirePacket) => packet.opcode == opcode)

let mapEffect = ({time, size, prefix}: Capture.wirePacket): mapEffect => {
  let bytes = Capture.bytes(prefix)
  if Capture.length(bytes) < 9 {
    {time, size, instance: Null.null, flags: Null.null, location: Null.null}
  } else {
    let instance = Capture.readU32(bytes, 0)
    {
      time,
      size,
      instance: instance == 0.0 ? Null.null : Null.make(instance),
      flags: Null.make(Capture.readU32(bytes, 4)),
      location: Null.make(Capture.readU8(bytes, 8)),
    }
  }
}
let inspectSingleMapEffect = (text, opcode): mapReport => {
  let captures = Capture.inspect(text)
  {
    version: 1,
    kind: "map_effect_inspection",
    source: captures.source,
    opcode,
    minimum: 9,
    packets: matching(captures, opcode)->Array.map(mapEffect),
  }
}

let cast = ({time, size, prefix}: Capture.wirePacket): cast => {
  let bytes = Capture.bytes(prefix)
  let fields = if min(size, Capture.length(bytes)) >= 30 {
    let rawRadians = Capture.readFloat(bytes, 16)
    Null.make({
      action: Capture.readU16(bytes, 0),
      headingHex: Capture.hexWindow(bytes, 16, 20),
      packedRadians: Capture.packedHeading(Capture.readU16(bytes, 16)),
      floatRadians: Float.isFinite(rawRadians) ? Null.make(rawRadians) : Null.null,
      x: Capture.packedCoordinate(Capture.readU16(bytes, 24)),
      y: Capture.packedCoordinate(Capture.readU16(bytes, 28)),
      z: Capture.packedCoordinate(Capture.readU16(bytes, 26)),
    })
  } else {
    Null.null
  }
  {time, size, fields}
}
let inspectActorCast = (text, opcode): castReport => {
  let captures = Capture.inspect(text)
  {
    version: 1,
    kind: "actor_cast_inspection",
    source: captures.source,
    opcode,
    minimum: 30,
    packets: matching(captures, opcode)->Array.map(cast),
  }
}

let extra = (offset, {time, size, prefix}: Capture.wirePacket): extraAbility => {
  let bytes = Capture.bytes(prefix)
  let capturedBytes = Capture.length(bytes)
  if capturedBytes < offset + 6 {
    {time, size, capturedBytes, window: Null.null, x: Null.null, y: Null.null, z: Null.null}
  } else {
    let axis = relative =>
      Null.make(Capture.packedCoordinate(Capture.readU16(bytes, offset + relative)))
    {
      time,
      size,
      capturedBytes,
      window: Null.make(Capture.hexWindow(bytes, offset, offset + 6)),
      x: axis(0),
      y: axis(4),
      z: axis(2),
    }
  }
}
let inspectAbilityExtraAoe = (text, opcode, slots): extraReport => {
  let captures = Capture.inspect(text)
  let offset = 48 + 72 * slotCount(slots)
  {
    version: 1,
    kind: "ability_extra_aoe_inspection",
    source: captures.source,
    opcode,
    slots,
    payloadOffset: offset,
    readerMinimum: offset + 6,
    producerBytes: offset + 12,
    packets: matching(captures, opcode)->Array.map(extra(offset, _)),
  }
}
