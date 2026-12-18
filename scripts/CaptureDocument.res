open ZodSchema

type origin = | @as("packet") Packet | @as("operator") Operator | @as("profile") Profile
type source = {
  region: OpcodeProfile.region,
  build: string,
  @as("plugin_version") pluginVersion: string,
  @as("region_source") regionSource: origin,
}
type wirePacket = {
  @as("elapsed_ms") time: float,
  opcode: int,
  @as("payload_bytes") size: int,
  @as("header_hex") header: string,
  @as("payload_prefix_hex") prefix: string,
}
type document = {
  source: source,
  packets: array<wirePacket>,
  @as("payload_prefix_bytes") prefixSize: int,
}
type captured = {source: source, packets: array<wirePacket>, prefixSize: int}
type buffer

@module("node:buffer") @scope("Buffer") external fromHex: (string, @as("hex") _) => buffer = "from"
@send external readU32: (buffer, int) => float = "readUInt32LE"
@send external readU16: (buffer, int) => int = "readUInt16LE"
@send external readU8: (buffer, int) => int = "readUInt8"
@send external readFloat: (buffer, int) => float = "readFloatLE"
@send external subset: (buffer, int, int) => buffer = "subarray"
@send external asHex: (buffer, @as("hex") _) => string = "toString"
@get external length: buffer => int = "length"
@val @scope("JSON") external json: string => unknown = "parse"
@val external number: string => float = "Number"
@val @scope("Math") external float32: float => float = "fround"
@send external fixed: (float, int) => string = "toFixed"

let headerSize = 32
let maximumInt32 = 2_147_483_647
let maximumPrefixSize = 2364
let prefixSizes = [128, 1080, maximumPrefixSize]
let maximumReplayTimestamp = 253_402_300_799_999.0
let wireSource: t<source> = strict({
  "region": enumeration(OpcodeProfile.regions),
  "build": OpcodeProfile.buildId,
  "plugin_version": text()
  ->matchText(/^[0-9]+(?:\.[0-9]+){1,3}$/u)
  ->refine(version =>
    version
    ->String.split(".")
    ->Array.every(component => number(component) <= Int.toFloat(maximumInt32))
  ),
  "region_source": enumeration([Packet, Operator, Profile]),
})
let wirePacket: t<wirePacket> = strict({
  "elapsed_ms": finiteNumber()->integral->minFloat(0.0)->maxFloat(maximumReplayTimestamp),
  "opcode": integer()->minInt(0)->maxInt(65_535),
  "payload_bytes": integer()->minInt(0)->maxInt(maximumInt32 - headerSize),
  "header_hex": text()->matchText(/^[0-9A-F]{2}(?:-[0-9A-F]{2}){31}$/iu),
  "payload_prefix_hex": text()
  ->limitText(maximumPrefixSize * 3 - 1)
  ->matchText(/^(?:[0-9A-F]{2}(?:-[0-9A-F]{2})*)?$/iu),
})
let schema: t<document> = strict({
  "format_version": literal(1),
  "kind": literal("packet_capture"),
  "source": wireSource,
  "payload_prefix_bytes": literals(prefixSizes),
  "packets": wirePacket->array->maxItems(2048),
})

let compact = text => text->String.replaceRegExp(/-/g, "")
let bytes = text => fromHex(compact(text))
let hexWindow = (bytes, start, stop) => subset(bytes, start, stop)->asHex->String.toUpperCase
let inspect = raw => {
  let document = parse(schema, json(raw->String.replaceRegExp(/^\uFEFF/u, "")))
  let previous = ref(0.0)
  document.packets->Array.forEachWithIndex((packet, index) => {
    let header = bytes(packet.header)
    let captured = packet.prefix->compact->String.length / 2
    let identity = Int.toString(index + 1) ++ "."
    if (
      readU32(header, 0) != Int.toFloat(packet.size + headerSize) ||
      readU16(header, 18) != packet.opcode ||
      captured != min(packet.size, document.prefixSize)
    ) {
      JsError.throwWithMessage(
        "Inconsistent packet header or payload prefix at packet " ++ identity,
      )
    }

    // The order of simultaneous packets is evidence. A time regression must stay visible.
    if packet.time < previous.contents {
      JsError.throwWithMessage("Capture time regresses at packet " ++ identity)
    }
    previous := packet.time
  })
  ({source: document.source, prefixSize: document.prefixSize, packets: document.packets}: captured)
}

// Coordinates follow the packed single-precision conversion for lines 263 and 264.
let packedCoordinate = word =>
  number(fixed(float32(Int.toFloat(word) *. 3.0518043 *. 0.0099999998 -. 1000.0), 3))
let packedHeading = word =>
  number(fixed(Int.toFloat(word) *. 0.009587526 *. 0.0099999998 -. CompassGeometry.pi, 6))
