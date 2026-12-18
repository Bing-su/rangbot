open ZodSchema
open LogCodecFields

let base = {
  "time": LogWireFields.time,
}
let actorId = LogHexSchema.field(text()->matchText(/^[0-9a-f]{8}$/i), 8)
let fieldText = text()
let hex = text()->matchText(/^[0-9a-f]+$/i)
let word = text()->matchText(/^[0-9a-f]*$/i)
let count: t<raw> = union([
  variant(finiteNumber()->integral->nonnegativeFloat),
  variant(literal("")),
])
let coordinate: t<raw> = union([variant(finiteNumber()->finite), variant(literal(""))])
let words = word->array->readonly
let statusEffect: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "currentShield": count,
      "data0": word,
      "data1": word,
      "data2": word,
      "heading": coordinate,
      "hp": count,
      "jobLevelData": hex,
      "kind": literal("StatusEffect"),
      "lineType": literal("38"),
      "maxHp": count,
      "maxMp": count,
      "messageType": literal("StatusList"),
      "mp": count,
      "statusWords": words,
      "target": fieldText,
      "targetId": actorId,
      "x": coordinate,
      "y": coordinate,
      "z": coordinate,
    },
  ),
)
let statusList3: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": actorId,
      "kind": literal("StatusList3"),
      "lineType": literal("42"),
      "messageType": literal("StatusList3"),
      "name": fieldText,
      "statusWords": words,
    },
  ),
)
let statusEffectListForay3: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "currentHp": count,
      "currentMp": count,
      "currentShield": count,
      "heading": coordinate,
      "id": actorId,
      "jobLevelData": hex,
      "kind": literal("StatusEffectListForay3"),
      "lineType": literal("43"),
      "maxHp": count,
      "maxMp": count,
      "messageType": literal("StatusEffectListForay3"),
      "name": fieldText,
      "statusWords": words,
      "x": coordinate,
      "y": coordinate,
      "z": coordinate,
    },
  ),
)
let countInput: t<raw> = union([variant(LogWireFields.count), variant(literal(""))])
let coordinateInput: t<raw> = union([variant(LogWireFields.actDecimal), variant(literal(""))])
let inputSchema: t<LogEventTypes.event> = discriminated(
  "kind",
  [
    variant(
      statusEffect->extend({
        "currentShield": countInput,
        "heading": coordinateInput,
        "hp": countInput,
        "maxHp": countInput,
        "maxMp": countInput,
        "mp": countInput,
        "x": coordinateInput,
        "y": coordinateInput,
        "z": coordinateInput,
      }),
    ),
    variant(statusList3),
    variant(
      statusEffectListForay3->extend({
        "currentHp": countInput,
        "currentMp": countInput,
        "currentShield": countInput,
        "heading": coordinateInput,
        "maxHp": countInput,
        "maxMp": countInput,
        "x": coordinateInput,
        "y": coordinateInput,
        "z": coordinateInput,
      }),
    ),
  ],
)

let normalize = (record: ProtocolLogReader.recordData) => {
  let applyExtra = (fields, extra) =>
    LogObservations.simple(LogObservations.matching(fields), record)
    ->mergeObservation(extra)
    ->validateCandidate(inputSchema)
  switch record.kind {
  | "StatusEffect" =>
    applyExtra(
      [
        "currentShield",
        "data0",
        "data1",
        "data2",
        "heading",
        "hp",
        "jobLevelData",
        "maxHp",
        "maxMp",
        "mp",
        "target",
        "targetId",
        "x",
        "y",
        "z",
      ],
      {"statusWords": record.rawFields->Array.slice(~start=18)},
    )
  | "StatusList3" =>
    applyExtra(["id", "name"], {"statusWords": record.rawFields->Array.slice(~start=4)})
  | "StatusEffectListForay3" =>
    applyExtra(
      [
        "currentHp",
        "currentMp",
        "currentShield",
        "heading",
        "id",
        "jobLevelData",
        "maxHp",
        "maxMp",
        "name",
        "x",
        "y",
        "z",
      ],
      {"statusWords": record.rawFields->Array.slice(~start=15)},
    )
  | _ => None
  }
}
