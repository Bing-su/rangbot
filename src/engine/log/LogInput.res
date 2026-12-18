type event = {
  kind: string,
  zoneId?: string,
  playerId?: string,
  name?: string,
  job?: int,
}
type parsed = LogEventTypes.parsed
external eventView: LogEventTypes.event => event = "%identity"
let observation = (parsed: parsed) =>
  switch parsed {
  | Event({event}) => Some(eventView(event))
  | Invalid(_) | Ignored(_) => None
  }
type read = {parsed: parsed, record: option<ProtocolLogReader.recordData>}

type schema = ZodSchema.t<unknown>
@module("zod") @scope("z") external union: array<schema> => schema = "union"
@module("zod") @scope("z") external enumeration: array<string> => schema = "enum"
@module("zod") @scope("z") external literal: string => schema = "literal"
@module("zod") @scope("z") external strict: dict<schema> => schema = "strictObject"
@module("zod") @scope("z")
external discriminatedUnion: (string, array<schema>) => schema = "discriminatedUnion"
@send external readonly: schema => schema = "readonly"
@send external pipe: (schema, schema) => schema = "pipe"
@send external transform: (schema, 'value => 'result) => schema = "transform"
@send external optional: schema => schema = "optional"
@send external extend: (schema, dict<schema>) => schema = "extend"
@get external fields: schema => dict<schema> = "shape"
@val @scope("Object")
external merge: (dict<schema>, dict<schema>, dict<schema>) => dict<schema> = "assign"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
@val external toNumber: string => float = "Number"

let count: schema = ZodSchema.variant(LogWireFields.count)
let decimal: schema = ZodSchema.variant(LogWireFields.decimal)
let actDecimal: schema = ZodSchema.variant(LogWireFields.actDecimal)
let definition = name => LogEventCodecs.codecs->Dict.getUnsafe(name)
let field = (schema, key) => fields(schema)->Dict.getUnsafe(key)
let extendEvent = (name, changes) => definition(name)->extend(changes)
let numeric = (name, key) => pipe(count, field(definition(name), key))
let flag = (off, on) => enumeration([off, on])->transform(value => value == on)
let orEmpty = schema => union([schema, literal("")])

let hp = numeric("gainsEffect", "targetMaxHp")
let positionFields = dict{
  "heading": decimal,
  "x": decimal,
  "y": decimal,
  "z": decimal,
}
let optionalCoordinate = orEmpty(decimal)
let actionResource = orEmpty(count)
let actionCoordinate = orEmpty(actDecimal)
let actionSnapshot = strict(
  dict{
    "currentHp": actionResource,
    "currentMp": actionResource,
    "heading": actionCoordinate,
    "maxHp": actionResource,
    "maxMp": actionResource,
    "x": actionCoordinate,
    "y": actionCoordinate,
    "z": actionCoordinate,
  },
)->readonly
let actionInput = dict{
  "sourceSnapshot": actionSnapshot,
  "targetCount": count,
  "targetIndex": count,
  "targetSnapshot": actionSnapshot,
}
let usingInput = {
  let coordinate = optional(actionCoordinate)
  dict{
    "castTimeMs": definition("secondsToMilliseconds"),
    "x": coordinate,
    "y": coordinate,
    "z": coordinate,
    "heading": coordinate,
  }
}

let partyInput = dict{
  "partyCount": numeric("party", "partyCount"),
  "members": field(definition("party"), "members")->transform(values =>
    values->Array.map(String.toUpperCase)
  ),
}
let statusInput = dict{
  "durationMs": definition("secondsToMilliseconds"),
  // The producer leaves source HP empty when its combatant lookup has no result.
  "sourceMaxHp": union([hp, literal("")->transform(_ => Null.null)]),
  "targetMaxHp": hp,
}
let combatInput = {
  let boolean = flag("0", "1")
  dict{
    "inACTCombat": boolean,
    "inGameCombat": boolean,
    "isACTChanged": boolean,
    "isGameChanged": boolean,
  }
}
let abilityExtraInput = {
  let abilityExtra = definition("abilityExtra")
  let changes = dict{
    "dataFlag": enumeration(["0", "1"])->transform(toNumber)->pipe(field(abilityExtra, "dataFlag")),
    "heading": decimal,
    "x": optionalCoordinate,
    "y": optionalCoordinate,
    "z": optionalCoordinate,
  }
  strict(merge(Dict.make(), fields(abilityExtra), changes))->pipe(abilityExtra)
}
let finderFields = [
  "explorerMode",
  "levelSync",
  "minimalItemLevel",
  "silenceEcho",
  "unrestrictedParty",
]
let finderInput = {
  let fields =
    finderFields->Array.map(key => (key, numeric("contentFinderSettings", key)))->Dict.fromArray
  fields->Dict.set("inContentFinderContent", flag("False", "True"))
  fields
}

let schema = discriminatedUnion(
  "kind",
  [
    definition("zone"),
    extendEvent("cast", usingInput),
    definition("player"),
    extendEvent("playerStats", dict{"job": numeric("playerStats", "job")}),
    definition("gameLog"),
    definition("headMarker"),
    extendEvent("ability", actionInput),
    extendEvent("aoeAbility", actionInput),
    extendEvent("party", partyInput),
    extendEvent("gainsEffect", statusInput),
    definition("losesEffect"),
    extendEvent("actorMove", positionFields),
    extendEvent("actorSetPos", positionFields),
    definition("spawnNpcExtra"),
    definition("actorControlExtra"),
    definition("actorControlSelfExtra"),
    extendEvent(
      "lineRegistration",
      dict{
        "id": numeric("lineRegistration", "id"),
        "version": numeric("lineRegistration", "version"),
      },
    ),
    definition("mapEffect"),
    extendEvent("inCombat", combatInput),
    definition("rsvData"),
    definition("networkCancelAbility"),
    definition("wasDefeated"),
    extendEvent("networkRaidMarker", dict{"x": decimal, "y": decimal, "z": decimal}),
    definition("networkTargetMarker"),
    definition("nameToggle"),
    definition("tether"),
    definition("map"),
    definition("systemLogMessage"),
    definition("fateDirector"),
    definition("ceDirector"),
    extendEvent("startsUsingExtra", positionFields),
    abilityExtraInput,
    extendEvent("contentFinderSettings", finderInput),
    definition("npcYell"),
    extendEvent("battleTalk2", dict{"displayMs": numeric("battleTalk2", "displayMs")}),
    extendEvent("countdown", dict{"countdownTime": numeric("countdown", "countdownTime")}),
    definition("countdownCancel"),
  ],
)

let families = [
  CombatantLogCodecs.normalize,
  StatusLogCodecs.normalize,
  PeriodicLogCodecs.normalize,
  GaugeLogCodecs.normalize,
  DirectorLogCodecs.normalize,
]
let ignored = (): parsed => Ignored({})
let invalid = (): parsed => Invalid({})
let eventSchema: ZodSchema.t<LogEventTypes.event> = ZodSchema.variant(schema)

let normalize = record =>
  switch families->Array.findMap(normalize => normalize(record)) {
  | Some(Accepted({event})) => LogEventTypes.Event({event: event})
  | Some(Malformed(_)) => invalid()
  | None =>
    switch LogObservations.project(record) {
    | None => ignored()
    | Some(observation) =>
      switch ZodSchema.safeParse(eventSchema, observation).data {
      | Some(event) => LogEventTypes.Event({event: freeze(event)})
      | None => invalid()
      }
    }
  }

let read = line =>
  switch ProtocolLogReader.parse(line) {
  | ProtocolLogReader.Event({event}) => {parsed: normalize(event), record: Some(event)}
  | ProtocolLogReader.Ignored(_) => {parsed: ignored(), record: None}
  | ProtocolLogReader.Invalid(_) => {parsed: invalid(), record: None}
  }

type input = {read: string => read}
let logInput: input = {read: read}
