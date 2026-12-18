open ZodSchema
open LogCodecFields

let base = {
  "time": LogWireFields.time,
}
let hex = LogHexSchema.field(text()->matchText(HexFields.hexDigits), 0)
let word = LogHexSchema.field(text()->matchText(/^[0-9a-f]*$/i), 2)
let actorControl: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "command": hex,
      "data0": word,
      "data1": word,
      "data2": word,
      "data3": word,
      "instance": hex,
      "kind": literal("ActorControl"),
      "lineType": literal("33"),
      "messageType": literal("Director"),
    },
  ),
)
let inputSchema: t<LogEventTypes.event> = variant(actorControl)

let normalize = (record: ProtocolLogReader.recordData) => {
  let apply = fields =>
    LogObservations.simple(LogObservations.matching(fields), record)->validateCandidate(inputSchema)
  switch record.kind {
  | "ActorControl" => apply(["command", "data0", "data1", "data2", "data3", "instance"])
  | _ => None
  }
}
