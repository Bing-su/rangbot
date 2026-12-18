open ZodSchema
open LogCodecFields

let base = {
  "time": LogWireFields.time,
}
let actorId = LogHexSchema.field(text()->matchText(/^[0-9a-f]{8}$/i), 8)
let fieldText = text()
let word = text()->matchText(/^[0-9a-f]*$/i)
let count: t<raw> = union([
  variant(finiteNumber()->integral->nonnegativeFloat),
  variant(literal("")),
])
let coordinate: t<raw> = union([variant(finiteNumber()->finite), variant(literal(""))])
let networkDoT: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "currentHp": count,
      "currentMp": count,
      "damage": word,
      "damageType": word,
      "effectId": LogHexSchema.field(word->clone, 0),
      "heading": coordinate,
      "id": actorId,
      "kind": literal("NetworkDoT"),
      "lineType": literal("24"),
      "maxHp": count,
      "maxMp": count,
      "messageType": literal("DoTHoT"),
      "name": fieldText,
      "source": fieldText,
      "sourceCurrentHp": count,
      "sourceCurrentMp": count,
      "sourceHeading": coordinate,
      "sourceId": LogHexSchema.field(word->clone, 8),
      "sourceMaxHp": count,
      "sourceMaxMp": count,
      "sourceX": coordinate,
      "sourceY": coordinate,
      "sourceZ": coordinate,
      "which": fieldText,
      "x": coordinate,
      "y": coordinate,
      "z": coordinate,
    },
  ),
)
let countInput: t<raw> = union([variant(LogWireFields.count), variant(literal(""))])
let coordinateInput: t<raw> = union([variant(LogWireFields.actDecimal), variant(literal(""))])
let inputSchema: t<LogEventTypes.event> = networkDoT->extend({
  "currentHp": countInput,
  "currentMp": countInput,
  "heading": coordinateInput,
  "maxHp": countInput,
  "maxMp": countInput,
  "sourceCurrentHp": countInput,
  "sourceCurrentMp": countInput,
  "sourceHeading": coordinateInput,
  "sourceMaxHp": countInput,
  "sourceMaxMp": countInput,
  "sourceX": coordinateInput,
  "sourceY": coordinateInput,
  "sourceZ": coordinateInput,
  "x": coordinateInput,
  "y": coordinateInput,
  "z": coordinateInput,
})

let normalize = (record: ProtocolLogReader.recordData) => {
  let apply = fields =>
    LogObservations.simple(LogObservations.matching(fields), record)->validateCandidate(inputSchema)
  switch record.kind {
  | "NetworkDoT" =>
    apply([
      "currentHp",
      "currentMp",
      "damage",
      "damageType",
      "effectId",
      "heading",
      "id",
      "maxHp",
      "maxMp",
      "name",
      "source",
      "sourceCurrentHp",
      "sourceCurrentMp",
      "sourceHeading",
      "sourceId",
      "sourceMaxHp",
      "sourceMaxMp",
      "sourceX",
      "sourceY",
      "sourceZ",
      "which",
      "x",
      "y",
      "z",
    ])
  | _ => None
  }
}
