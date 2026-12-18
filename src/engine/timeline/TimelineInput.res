type logEvent
type overlayMessage
type overlayEvent
type logField
@unboxed
type value = Text(string) | Number(float) | Flag(bool)
type format = Preserve | Hex | NonemptyHex | Decimal | Binary
type field = {name: string, source: string, format: format}
type projection = {kind: string, fields: array<field>}

@get external kind: logEvent => string = "kind"
@get_index external fieldValue: (logEvent, string) => option<value> = ""
@get external overlayEvent: overlayMessage => overlayEvent = "event"
@get external overlayType: overlayEvent => string = "type"
@get external overlayZoneId: overlayEvent => float = "zoneID"
@get external overlayZoneName: overlayEvent => Nullable.t<string> = "zoneName"
@get external inActCombat: overlayEvent => bool = "inACTCombat"
@get external inGameCombat: overlayEvent => bool = "inGameCombat"
@send external hexadecimal: (float, @as(16) _) => string = "toString"
@val external decimal: float => string = "String"
@module("../log/LogFields.res.js")
external fieldOf: (string, string) => option<logField> = "fieldOf"

let field = (name, format) => {name, source: name, format}
let fields = (names, format) => names->Array.map(name => field(name, format))
let alias = (name, source, format) => {name, source, format}
let actor = [
  field("source", Preserve),
  field("sourceId", Hex),
  field("target", Preserve),
  field("targetId", Hex),
]
let ability = actor->Array.concat([alias("id", "abilityId", Hex)])
let control = fields(["category", "id", "param1", "param2", "param3", "param4"], Hex)
let countdown = [field("id", Hex), field("name", Preserve), field("worldId", Hex)]
let effect = actor->Array.concat(fields(["count", "effectId"], Hex))
let combat = fields(["inACTCombat", "inGameCombat", "isACTChanged", "isGameChanged"], Binary)
let changeZone = [alias("id", "zoneId", Hex), field("name", Preserve)]
let chat = [field("code", Hex), alias("line", "text", Preserve)]
let marker = [alias("id", "markerId", Hex), field("target", Preserve), field("targetId", Hex)]

// The same readers define the authored vocabulary and project the validated log events.
let logProjections =
  [
    ("ActorControl", fields(["command", "data0", "data1", "data2", "data3", "instance"], Hex)),
    ("ActorControlExtra", control),
    ("ActorControlSelfExtra", control->Array.concat(fields(["param5", "param6"], Hex))),
    (
      "AddedCombatant",
      [
        field("id", Hex),
        field("name", Preserve),
        ...fields(["npcBaseId", "npcNameId", "job", "level", "ownerId", "worldId"], Hex),
      ],
    ),
    (
      "BattleTalk2",
      [
        field("displayMs", Decimal),
        ...fields(["instance", "instanceContentTextId", "npcId", "npcNameId"], Hex),
      ],
    ),
    ("Countdown", countdown->Array.concat([field("countdownTime", Decimal), field("result", Hex)])),
    ("CountdownCancel", countdown),
    ("GainsEffect", effect),
    ("LosesEffect", effect),
    ("MapEffect", [field("flags", Hex), field("location", Hex), field("instance", NonemptyHex)]),
    (
      "NameToggle",
      [
        field("id", Hex),
        field("name", Preserve),
        field("targetId", Hex),
        field("targetName", Preserve),
        field("toggle", Hex),
      ],
    ),
    (
      "NetworkCancelAbility",
      [field("id", Hex), ...fields(["name", "reason", "source"], Preserve), field("sourceId", Hex)],
    ),
    ("NpcYell", fields(["npcId", "npcNameId", "npcYellId"], Hex)),
    ("SpawnNpcExtra", fields(["id", "parentId", "tetherId", "animationState"], Hex)),
    ("StartsUsing", ability),
    ("SystemLogMessage", fields(["instance", "id", "param0", "param1", "param2"], Hex)),
    ("Tether", actor->Array.concat([field("id", Hex)])),
    ("WasDefeated", actor),
    ("InCombat", combat),
  ]->Array.map(((kind, fields)) => (kind, {kind, fields}))

let projections =
  logProjections->Array.concat([
    ("zone", {kind: "ChangeZone", fields: changeZone}),
    ("Ability", {kind: "Ability", fields: ability}),
    ("NetworkAOEAbility", {kind: "Ability", fields: ability}),
    ("gameLog", {kind: "GameLog", fields: chat}),
    ("headMarker", {kind: "HeadMarker", fields: marker}),
  ])

// Check declarations against the owning log schema when building the vocabulary.
let vocabulary = Map.make()
let readers = Map.make()
projections->Array.forEach(((producer, projection)) => {
  let names = projection.fields->Array.map(field => {
    if fieldOf(producer, field.source)->Option.isNone {
      JsError.throwWithMessage(
        "Unknown log field in timeline projection: " ++ producer ++ "." ++ field.source,
      )
    }
    field.name
  })
  vocabulary->Map.set(projection.kind, names->Set.fromArray)
  readers->Map.set(producer, projection)
})
let transitionNames = ["isGameEntering", "isGameLeaving"]
vocabulary
->Map.get("InCombat")
->Option.forEach(available => transitionNames->Array.forEach(name => available->Set.add(name)))

let binary = flag => flag ? "1" : "0"

let format = (producer, field, value) =>
  switch (field.format, value) {
  | (_, None) => None
  | (Preserve, Some(Text(value))) => Some(value)
  | (NonemptyHex, Some(Text(""))) => None
  | (Hex | NonemptyHex, Some(Text(value))) => Some(value->String.toUpperCase)
  | (Decimal, Some(Number(value))) => Some(decimal(value))
  | (Binary, Some(Flag(value))) => Some(binary(value))
  | _ =>
    JsError.throwWithMessage(
      "Invalid log field in timeline projection: " ++ producer ++ "." ++ field.source,
    )
  }

let observation = event => {
  let producer = kind(event)
  readers
  ->Map.get(producer)
  ->Option.map(projection => {
    let fields = Dict.make()
    projection.fields->Array.forEach(field =>
      format(producer, field, fieldValue(event, field.source))->Option.forEach(
        value => fields->Dict.set(field.name, value),
      )
    )
    ({kind: projection.kind, fields}: TimelineSignal.observation)
  })
}

let message = message =>
  message->Option.flatMap(message => {
    let event = overlayEvent(message)
    switch overlayType(event) {
    | "ChangeZone" =>
      let fields = dict{"id": event->overlayZoneId->hexadecimal->String.toUpperCase}
      event
      ->overlayZoneName
      ->Nullable.toOption
      ->Option.forEach(name => fields->Dict.set("name", name))
      Some(({kind: "ChangeZone", fields}: TimelineSignal.observation))
    | "InCombat" =>
      // Only numbered line 260 supplies the producer's change flags.
      let fields = dict{
        "inACTCombat": binary(inActCombat(event)),
        "inGameCombat": binary(inGameCombat(event)),
      }
      Some(({kind: "InCombat", fields}: TimelineSignal.observation))
    | _ => None
    }
  })

let withCombatTransition = (signal: TimelineSignal.observation, transition) => {
  let fields =
    signal.fields
    ->Dict.toArray
    ->Array.concat([
      ("isGameEntering", binary(transition == Some(WorldState.Entered))),
      ("isGameLeaving", binary(transition == Some(WorldState.Left))),
    ])
    ->Dict.fromArray
  ({kind: signal.kind, fields}: TimelineSignal.observation)
}

let inspect = document => TimelineSubscription.inspect(vocabulary, document)

let timelineInput = {
  "inspect": inspect,
  "message": message,
  "observation": observation,
  "tracksAbilityExecution": TimelineSubscription.tracksAbilityExecution,
  "withCombatTransition": withCombatTransition,
}
