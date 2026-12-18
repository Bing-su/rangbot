type recordData = ProtocolLogReader.recordData
type candidate = {kind: string}
type aliases = array<(string, string)>
type header = {kind: string, time: string, lineType?: string, messageType?: string}

@val @scope("Object")
external withFields: (header, 'fields) => candidate = "assign"

let matching = names => names->Array.map(name => (name, name))
let pick = (record: recordData, fields: aliases) =>
  fields->Array.map(((name, source)) => (name, record.fields->Dict.get(source)))->Dict.fromArray

let canonical = (record: recordData, kind): header => {kind, time: record.time}
let producer = (record: recordData): header => {
  kind: record.kind,
  time: record.time,
  lineType: record.lineType,
  messageType: record.messageType,
}

let simple = (fields, record) => withFields(producer(record), pick(record, fields))
let renamed = (kind, fields, record) => withFields(canonical(record, kind), pick(record, fields))

// The wire header is kept only on observations whose canonical schema includes it.
let headMarker = (record: recordData) => {
  let fields = [("markerId", "id"), ...matching(["target", "targetId"])]
  let fields =
    record.fields->Dict.get("data0")->Option.isSome
      ? fields->Array.concat([("data0", "data0")])
      : fields
  renamed("headMarker", fields, record)
}

type party = {members: array<string>, partyCount: option<string>}
let partyList = (record: recordData) =>
  withFields(
    canonical(record, "party"),
    {
      members: record.rawFields->Array.slice(~start=3),
      partyCount: record.fields->Dict.get("partyCount"),
    },
  )

type effectWord = {flags: option<string>, value: option<string>}
type abilityPayload = {
  ability: option<string>,
  abilityId: option<string>,
  actionSequence: option<string>,
  effects: array<effectWord>,
  metadata: dict<option<string>>,
  source: option<string>,
  sourceId: option<string>,
  sourceSnapshot: dict<option<string>>,
  target: option<string>,
  targetCount: option<string>,
  targetId: option<string>,
  targetIndex: option<string>,
  targetSnapshot: dict<option<string>>,
}

let snapshotFields = ["currentHp", "currentMp", "heading", "maxHp", "maxMp", "x", "y", "z"]
let sourceSnapshot = matching(snapshotFields)
let targetSnapshot = snapshotFields->Array.map(name => {
  let initial = name->String.slice(~start=0, ~end=1)->String.toUpperCase
  (name, "target" ++ initial ++ name->String.slice(~start=1))
})
let actionMetadata = matching([
  "actionAnimationId",
  "actionId",
  "animationLockTime",
  "effectDisplayType",
  "ownerId",
  "ownerName",
  "rotationHex",
])

let ability = (record: recordData) => {
  let get = key => record.fields->Dict.get(key)
  let effects = Array.fromInitializer(~length=8, index => {
    flags: record.rawFields->Array.get(8 + index * 2),
    value: record.rawFields->Array.get(9 + index * 2),
  })
  let fields: abilityPayload = {
    ability: get("ability"),
    abilityId: get("id"),
    actionSequence: get("sequence"),
    effects,
    metadata: pick(record, actionMetadata),
    source: get("source"),
    sourceId: get("sourceId"),
    sourceSnapshot: pick(record, sourceSnapshot),
    target: get("target"),
    targetCount: get("targetCount"),
    targetId: get("targetId"),
    targetIndex: get("targetIndex"),
    targetSnapshot: pick(record, targetSnapshot),
  }
  withFields(producer(record), fields)
}

let actors = ["source", "sourceId", "target", "targetId"]
let effect = matching(["count", "effect", "effectId", ...actors])
let position = ["heading", "x", "y", "z"]
let control = ["category", "id", "param1", "param2", "param3", "param4"]
let system =
  [
    ("ActorMove", ["heading", "id", "x", "y", "z", "moveType"]),
    ("ActorSetPos", ["heading", "id", "x", "y", "z"]),
    ("SpawnNpcExtra", ["animationState", "id", "parentId", "tetherId"]),
    ("ActorControlExtra", control),
    ("ActorControlSelfExtra", control->Array.concat(["param5", "param6"])),
    ("LineRegistration", ["id", "name", "source", "version"]),
    ("MapEffect", ["flags", "instance", "location"]),
    ("InCombat", ["inACTCombat", "inGameCombat", "isACTChanged", "isGameChanged"]),
    ("RSVData", ["key", "locale", "value"]),
    ("NetworkCancelAbility", ["id", "name", "reason", "source", "sourceId"]),
    ("WasDefeated", actors),
    ("NetworkRaidMarker", ["id", "name", "operation", "waymark", "x", "y", "z"]),
    ("NetworkTargetMarker", ["id", "name", "operation", "targetId", "targetName", "waymark"]),
    ("NameToggle", ["id", "name", "targetId", "targetName", "toggle"]),
    ("Tether", ["id", ...actors]),
    ("Map", ["id", "placeName", "placeNameSub", "regionName"]),
    ("SystemLogMessage", ["id", "instance", "param0", "param1", "param2"]),
    ("FateDirector", ["category", "fateId", "progress"]),
    ("CEDirector", ["ceKey", "numPlayers", "popTime", "progress", "status", "timeRemaining"]),
    ("StartsUsingExtra", ["heading", "id", "sourceId", "x", "y", "z"]),
    (
      "AbilityExtra",
      ["animationTargetId", "dataFlag", "globalEffectCounter", "id", "sourceId", ...position],
    ),
    (
      "ContentFinderSettings",
      [
        "explorerMode",
        "inContentFinderContent",
        "levelSync",
        "minimalItemLevel",
        "silenceEcho",
        "unrestrictedParty",
        "zoneId",
        "zoneName",
      ],
    ),
    ("NpcYell", ["npcId", "npcNameId", "npcYellId"]),
    ("BattleTalk2", ["displayMs", "instance", "instanceContentTextId", "npcId", "npcNameId"]),
    ("Countdown", ["countdownTime", "id", "name", "result", "worldId"]),
    ("CountdownCancel", ["id", "name", "worldId"]),
  ]->Array.map(((kind, fields)) => (kind, simple(matching(fields), _)))

let renamedObservations =
  [
    ("ChangeZone", "zone", [("name", "name"), ("zoneId", "id")]),
    ("ChangedPlayer", "player", [("name", "name"), ("playerId", "id")]),
    ("PlayerStats", "playerStats", matching(["job"])),
    ("GameLog", "gameLog", [("code", "code"), ("text", "line")]),
    (
      "StartsUsing",
      "StartsUsing",
      [
        ("ability", "ability"),
        ("abilityId", "id"),
        ("castTimeMs", "castTime"),
        ...matching(["x", "y", "z", "heading", ...actors]),
      ],
    ),
    (
      "GainsEffect",
      "GainsEffect",
      effect->Array.concat(
        [("durationMs", "duration"), ...matching(["sourceMaxHp", "targetMaxHp"])],
      ),
    ),
    ("LosesEffect", "LosesEffect", effect),
  ]->Array.map(((name, kind, fields)) => (name, renamed(kind, fields, _)))

let observations =
  system
  ->Array.concat(renamedObservations)
  ->Array.concat([
    ("HeadMarker", headMarker),
    ("PartyList", partyList),
    ("Ability", ability),
    ("NetworkAOEAbility", ability),
  ])
  ->Map.fromArray

// Unmapped families retain the raw record without emitting a canonical observation.
let project = (record: recordData) =>
  observations->Map.get(record.kind)->Option.map(read => read(record))
