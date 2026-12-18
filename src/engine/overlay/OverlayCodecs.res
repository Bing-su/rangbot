open ZodSchema

type raw = unknown
type issue = {message: string, path: array<string>}
type discriminator = {value: string}
type eventName = {@as("type") eventType: discriminator}
type member = {id: string, objectId: float, flags: int}
type party = {party: array<member>}
type logLine = {rawLine: string, line: array<string>}
type status = {status: string, rawStatus: float}

@module("zod") @scope("z") external json: unit => t<raw> = "json"
@module("zod") @scope("z") external custom: (raw => bool) => t<OverlayDecoder.header> = "custom"
@send external catchAll: (t<'value>, t<raw>) => t<'value> = "catchall"
@send external refineAt: (t<'value>, 'value => bool, issue) => t<'value> = "refine"
@send external safeInteger: t<float> => t<float> = "safe"
@send external hex: (float, int) => string = "toString"
@get external discriminant: t<raw> => eventName = "shape"
@val @scope("Object") external addFields: (dict<raw>, 'base, 'fields) => 'combined = "assign"
external decoderSchema: t<'value> => OverlayDecoder.schema<'value> = "%identity"
external untrusted: raw => OverlayDecoder.untrusted = "%identity"

let json = json()
let unsigned = maximum => finiteNumber()->integral->minFloat(0.0)->maxFloat(maximum)
let uint = unsigned(4_294_967_295.0)
let byte = unsigned(255.0)
let ushort = unsigned(65_535.0)
let integer = int32()
let finite = finiteNumber()->finite
let nullableText = text()->nullable
let signed64: t<raw> = union([
  variant(finiteNumber()->integral->safeInteger),
  variant(text()->refine(OverlayDecoder.signed64Text)),
])
let withExtras = fields => object(fields)->catchAll(json)
let message = (eventType, fields) =>
  withExtras(addFields(Dict.make(), {"type": literal(eventType)}, fields))

let effect: t<raw> = withExtras({
  "BuffID": ushort,
  "Stack": ushort,
  "Timer": finite,
  "ActorID": uint,
  "isOwner": boolean(),
})->readonly
let effects = effect->array->nullable
let combatant: t<raw> = withExtras({
  "ID": uint,
  "OwnerID": uint,
  "Type": byte,
  "MonsterType": byte,
  "Status": byte,
  "ModelStatus": integer,
  "AggressionStatus": byte,
  "TargetID": uint,
  "IsTargetable": boolean(),
  "Job": byte,
  "Name": nullableText,
  "CurrentHP": integer,
  "MaxHP": integer,
  "PosX": finite,
  "PosY": finite,
  "PosZ": finite,
  "Heading": finite,
  "Radius": finite,
  "Distance": nullableText,
  "EffectiveDistance": nullableText,
  "Effects": effects,
  "BNpcID": uint,
  "CurrentMP": integer,
  "MaxMP": integer,
  "Level": byte,
  "BNpcNameID": uint,
  "WorldID": ushort,
  "CurrentWorldID": ushort,
  "NPCTargetID": uint,
  "CurrentGP": ushort,
  "MaxGP": ushort,
  "CurrentCP": ushort,
  "MaxCP": ushort,
  "PCTargetID": uint,
  "IsCasting1": byte,
  "IsCasting2": byte,
  "CastBuffID": uint,
  "CastTargetID": uint,
  "CastGroundTargetX": finite,
  "CastGroundTargetY": finite,
  "CastGroundTargetZ": finite,
  "CastDurationCurrent": finite,
  "CastDurationMax": finite,
  "TransformationId": finiteNumber()->integral->minFloat(-32_768.0)->maxFloat(32_767.0),
  "WeaponId": byte,
})->readonly
let enmity: t<raw> = withExtras({
  "ID": uint,
  "OwnerID": uint,
  "Name": nullableText,
  "Enmity": uint,
  "isMe": boolean(),
  "HateRate": integer,
  "Job": byte,
})->readonly
let aggro: t<raw> = withExtras({
  "ID": uint,
  "Name": nullableText,
  "HateRate": integer,
  "Order": integer,
  "isCurrentTarget": boolean(),
  "IsTargetable": boolean(),
  "CurrentHP": integer,
  "MaxHP": integer,
  "Target": enmity->nullable,
  "Effects": effects,
})->readonly
let enmityHud: t<raw> = withExtras({
  "Order": integer,
  "ID": uint,
  "HPPercent": uint,
  "EnmityPercent": uint,
  "CastPercent": uint,
})->readonly
let targetable: t<raw> = withExtras({
  "ID": uint,
  "Name": nullableText,
  "CurrentHP": integer,
  "MaxHP": integer,
  "IsEngaged": boolean(),
  "EffectiveDistance": byte,
})->readonly
let partyMember: t<member> =
  withExtras({
    "id": text()->matchText(HexFields.hexDigits),
    "name": nullableText,
    "worldId": ushort,
    "job": byte,
    "level": byte,
    "inParty": boolean(),
    "contentId": signed64,
    "flags": byte,
    "objectId": uint,
    "territoryType": ushort,
    "partyType": enumeration([
      "Solo",
      "Party",
      "AllianceA",
      "AllianceB",
      "AllianceC",
      "AllianceD",
      "AllianceE",
      "AllianceF",
    ]),
  })
  // The producer formats actor id from objectId and emits only occupied slots.
  ->refineAt(
    member => HexFields.sameHex(member.id, hex(member.objectId, 16)),
    {
      message: "Party member id does not match objectId",
      path: ["id"],
    },
  )
  ->refineAt(
    member => mod(member.flags, 2) == 1,
    {
      message: "Party member slot is not present",
      path: ["flags"],
    },
  )
  ->readonly

let partyInfo: t<raw> = withExtras({
  "allianceFlags": byte,
  "memberCount": byte,
  "partyId": signed64,
  "partyId_2": signed64,
  "partyLeaderIndex": uint,
  "currentPartyFlags": uint,
})->readonly

// These codes and the fallback follow the pinned ActorControl StatusMap.
let onlineStatusLabels = Map.fromArray([
  (0.0, "Online"),
  (12.0, "Busy"),
  (15.0, "InCutscene"),
  (17.0, "AFK"),
  (21.0, "LookingToMeld"),
  (22.0, "RP"),
  (23.0, "LookingForParty"),
])
let onlineStatus: t<status> =
  message(
    "OnlineStatusChanged",
    {"target": uint, "rawStatus": uint, "status": text()},
  )->refineAt(
    event => event.status == onlineStatusLabels->Map.get(event.rawStatus)->Option.getOr("Unknown"),
    {message: "Online status label does not match rawStatus", path: ["status"]},
  )

let logLine: t<logLine> = message("LogLine", {"line": text()->array, "rawLine": text()})
// The producer splits rawLine verbatim. Both representations must describe the same record.
->refineMessage(event => {
  let fields = event.rawLine->String.split("|")
  fields->Array.length == event.line->Array.length &&
    fields->Array.everyWithIndex((field, index) => event.line->Array.get(index) == Some(field))
}, "LogLine fields do not match rawLine")
let partyChanged: t<party> = message(
  "PartyChanged",
  {
    "party": partyMember->array,
    "partyInfo": partyInfo,
    "debugPartyStruct": json->optional,
  },
)->refineAt(event => {
  // Occupied slots can share an ID only when the producer has no actor for those slots.
  let ids =
    event.party->Array.filterMap(member =>
      member.objectId == 0.0 || member.objectId == 3_758_096_384.0 ? None : Some(member.objectId)
    )
  ids->Set.fromArray->Set.size == ids->Array.length
}, {message: "Party roster contains duplicate actor IDs", path: ["party"]})

let gaugeChanged: t<JobGauge.capture> =
  JobGauge.schema
  ->extend({
    "type": literal("JobGaugeChanged"),
    "Data": record(text(), json)->nullable,
    "BaseObject": json->optional,
  })
  ->catchAll(json)
  // Only our known native layout can extend the producer's original eight-byte window.
  ->refineMessage(
    (capture: JobGauge.capture) =>
      capture.layout == Some(JobGauge.layout) || capture.bytes->Array.length == 8,
    "Unidentified job gauge capture must retain the producer's eight-byte shape",
  )

let exports = record(text(), nullableText)
// Preserve extensible JSON fields and ACT export keys from the producer.
let schemas: array<t<raw>> = [
  variant(logLine),
  message("ChangeZone", {"zoneID": uint, "zoneName": nullableText}),
  message(
    "ChangeMap",
    {
      "mapID": uint,
      "regionName": nullableText,
      "placeName": nullableText,
      "placeNameSub": nullableText,
    },
  ),
  message("ChangePrimaryPlayer", {"charID": uint, "charName": nullableText}),
  message("GameVersion", {"gameVersion": nullableText}),
  variant(onlineStatus),
  variant(partyChanged),
  variant(gaugeChanged),
  message(
    "EnmityTargetData",
    {
      "Target": combatant->nullable,
      "Focus": combatant->nullable,
      "Hover": combatant->nullable,
      "TargetOfTarget": combatant->nullable,
      "Entries": enmity->array->nullable,
    },
  ),
  message(
    "EnmityAggroList",
    {
      "AggroList": aggro->array->nullable,
      "EnmityHudList": enmityHud->array->nullable,
    },
  ),
  message("TargetableEnemies", {"TargetableEnemyList": targetable->array->nullable}),
  message("InCombat", {"inACTCombat": boolean(), "inGameCombat": boolean()}),
  message(
    "CombatData",
    {
      "Encounter": exports,
      "Combatant": record(text(), exports),
      "isActive": enumeration(["true", "false"]),
    },
  ),
  message("ImportedLogLines", {"logLines": text()->array}),
  message("BroadcastMessage", {"source": text(), "msg": json}),
]

let schema: t<OverlayDecoder.event> = discriminated("type", schemas->Array.map(variant))->readonly
let envelope: t<OverlayDecoder.header> = object({"type": text()})
let envelopeInput = custom(value => safeParse(envelope, value).data->Option.isSome)

let eventTypes = schemas->Array.map(schema => discriminant(schema).eventType.value)

let parseEvent = OverlayDecoder.createParser(
  decoderSchema(schema),
  decoderSchema(envelopeInput),
  eventTypes->Set.fromArray,
)
let parse = value => parseEvent(untrusted(value))
