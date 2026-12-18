open ZodSchema
open LogCodecFields

let base = {
  "time": LogWireFields.time,
}
let hex32 = LogHexSchema.field(text()->matchText(/^[0-9a-f]{8}$/i), 8)
let optionalHex = text()->matchText(/^[0-9a-f]*$/i)
let optionalId = LogHexSchema.field(optionalHex->clone, 0)
let optionalActorId = LogHexSchema.field(optionalHex->clone, 8)
let optionalByte = LogHexSchema.field(optionalHex->clone, 2)
let optionalCoordinate: t<raw> = union([variant(finiteNumber()->finite), variant(literal(""))])
let memoryEntry: t<(string, string)> = pair(text()->minText(1), text())->readonly
let optionalCount: t<raw> = union([
  variant(finiteNumber()->integral->nonnegativeFloat),
  variant(literal("")),
])
// Actor snapshots can omit resources or position. An empty slot stays distinct from zero.
let combatantFields = withFields(
  Dict.make(),
  base,
  {
    "currentHp": optionalCount,
    "currentMp": optionalCount,
    "heading": optionalCoordinate,
    "hp": optionalCount,
    "id": hex32,
    "job": optionalByte,
    "level": optionalByte,
    "mp": optionalCount,
    "name": text(),
    "npcBaseId": optionalId,
    "npcNameId": optionalId,
    "world": text(),
    "x": optionalCoordinate,
    "y": optionalCoordinate,
    "z": optionalCoordinate,
  },
)
let addedCombatant: t<raw> = strict(
  withFields(
    Dict.make(),
    combatantFields,
    {
      "kind": literal("AddedCombatant"),
      "lineType": literal("03"),
      "messageType": literal("AddCombatant"),
      "ownerId": optionalActorId,
      "worldId": optionalId,
    },
  ),
)
let removedCombatant: t<raw> = strict(
  withFields(
    Dict.make(),
    combatantFields,
    {
      "kind": literal("RemovedCombatant"),
      "lineType": literal("04"),
      "messageType": literal("RemoveCombatant"),
      "owner": optionalActorId,
    },
  ),
)
let combatantMemory: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "change": enumeration(["Add", "Change", "Remove"]),
      "entries": memoryEntry->array->readonly,
      "id": hex32,
      "kind": literal("CombatantMemory"),
      "lineType": literal("261"),
      "messageType": literal("261"),
    },
  ),
)
let coordinateInput: t<raw> = union([variant(LogWireFields.actDecimal), variant(literal(""))])
let countInput: t<raw> = union([variant(LogWireFields.count), variant(literal(""))])
let combatantNumbers = {
  "currentHp": countInput,
  "currentMp": countInput,
  "heading": coordinateInput,
  "hp": countInput,
  "mp": countInput,
  "x": coordinateInput,
  "y": coordinateInput,
  "z": coordinateInput,
}
let networkEffectResult: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "currentHp": optionalCount,
      "currentMp": optionalCount,
      "currentShield": optionalCount,
      "heading": optionalCoordinate,
      "id": hex32,
      "kind": literal("NetworkEffectResult"),
      "lineType": literal("37"),
      "maxHp": optionalCount,
      "maxMp": optionalCount,
      "messageType": literal("EffectResult"),
      "name": text(),
      "sequenceId": LogHexSchema.field(text()->matchText(HexFields.hexDigits), 0),
      "x": optionalCoordinate,
      "y": optionalCoordinate,
      "z": optionalCoordinate,
    },
  ),
)
let networkUpdateHP: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "currentHp": optionalCount,
      "currentMp": optionalCount,
      "heading": optionalCoordinate,
      "id": hex32,
      "kind": literal("NetworkUpdateHP"),
      "lineType": literal("39"),
      "maxHp": optionalCount,
      "maxMp": optionalCount,
      "messageType": literal("UpdateHp"),
      "name": text(),
      "x": optionalCoordinate,
      "y": optionalCoordinate,
      "z": optionalCoordinate,
    },
  ),
)
let inputSchema: t<LogEventTypes.event> = discriminated(
  "kind",
  [
    variant(addedCombatant->extend(combatantNumbers)),
    variant(removedCombatant->extend(combatantNumbers)),
    variant(combatantMemory),
    variant(
      networkEffectResult->extend({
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
    variant(
      networkUpdateHP->extend({
        "currentHp": countInput,
        "currentMp": countInput,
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

let combatantFields = [
  "currentHp",
  "currentMp",
  "heading",
  "hp",
  "id",
  "job",
  "level",
  "mp",
  "name",
  "npcBaseId",
  "npcNameId",
  "world",
  "x",
  "y",
  "z",
]
let normalize = (record: ProtocolLogReader.recordData) => {
  let apply = fields =>
    LogObservations.simple(LogObservations.matching(fields), record)->validateCandidate(inputSchema)
  let applyExtra = (fields, extra) =>
    LogObservations.simple(LogObservations.matching(fields), record)
    ->mergeObservation(extra)
    ->validateCandidate(inputSchema)
  switch record.kind {
  | "AddedCombatant" => apply(["ownerId", "worldId", ...combatantFields])
  | "RemovedCombatant" => apply(["owner", ...combatantFields])
  | "CombatantMemory" => applyExtra(["change", "id"], {"entries": record.repeating})
  | "NetworkEffectResult" =>
    apply([
      "currentHp",
      "currentMp",
      "currentShield",
      "heading",
      "id",
      "maxHp",
      "maxMp",
      "name",
      "sequenceId",
      "x",
      "y",
      "z",
    ])
  | "NetworkUpdateHP" =>
    apply(["currentHp", "currentMp", "heading", "id", "maxHp", "maxMp", "name", "x", "y", "z"])
  | _ => None
  }
}
