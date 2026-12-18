open ZodSchema
open LogCodecFields

let base = {
  "time": LogWireFields.time,
}
let actorId = LogHexSchema.field(text()->matchText(/^[0-9a-f]{8}$/i), 8)
let hex = text()->matchText(/^[0-9a-f]+$/i)
let count: t<raw> = union([
  variant(finiteNumber()->integral->nonnegativeFloat),
  variant(literal("")),
])
let networkGauge: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "data0": hex,
      "data1": hex,
      "data2": hex,
      "data3": hex,
      "id": actorId,
      "kind": literal("NetworkGauge"),
      "lineType": literal("31"),
      "messageType": literal("Gauge"),
    },
  ),
)
let limitBreak: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "bars": count,
      "kind": literal("LimitBreak"),
      "lineType": literal("36"),
      "messageType": literal("LimitBreak"),
      "valueHex": hex,
    },
  ),
)
let countInput: t<raw> = union([variant(LogWireFields.count), variant(literal(""))])
let inputSchema: t<LogEventTypes.event> = discriminated(
  "kind",
  [
    variant(networkGauge),
    variant(
      limitBreak->extend({
        "bars": countInput,
      }),
    ),
  ],
)

let normalize = (record: ProtocolLogReader.recordData) => {
  let apply = fields =>
    LogObservations.simple(LogObservations.matching(fields), record)->validateCandidate(inputSchema)
  switch record.kind {
  | "NetworkGauge" => apply(["data0", "data1", "data2", "data3", "id"])
  | "LimitBreak" => apply(["bars", "valueHex"])
  | _ => None
  }
}
