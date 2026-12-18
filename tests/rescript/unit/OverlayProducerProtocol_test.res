module Codec = OverlayCodecs
@module("$project/tests/fixtures/overlay-events.json") external examples: array<unknown> = "default"
@get external kind: unknown => string = "type"
@get external members: unknown => array<unknown> = "party"
@get external partyInfo: unknown => unknown = "partyInfo"
@val @scope("JSON") external encode: 'value => string = "stringify"
@val @scope("Number") external nan: float = "NaN"
@val @scope("Number") external maxSafeInteger: float = "MAX_SAFE_INTEGER"
@val @scope("Object") external assign: (dict<unit>, 'value, 'patch) => unknown = "assign"
let merge = (value, patch) => assign(dict{}, value, patch)
let parse = value => Codec.parse(Replay.raw(value))
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let verify = (name, test) => Vitest.verify("OverlayPlugin producer messages " ++ name, test)
let event = (actual, payload) => equal(actual, {"event": payload, "kind": "event"})
let invalid = actual => partial(parse(actual), {"kind": "invalid"})
let party = examples->Array.find(input => kind(input) == "PartyChanged")->Option.getOrThrow

let target = {
  "AggressionStatus": 3,
  "BNpcID": 1,
  "BNpcNameID": 1,
  "CastBuffID": 0,
  "CastDurationCurrent": 0,
  "CastDurationMax": 0,
  "CastGroundTargetX": 0,
  "CastGroundTargetY": 0,
  "CastGroundTargetZ": 0,
  "CastTargetID": 0,
  "CurrentCP": 0,
  "CurrentGP": 0,
  "CurrentHP": 200,
  "CurrentMP": 0,
  "CurrentWorldID": 0,
  "Distance": "10.00",
  "EffectiveDistance": "5.00",
  "Effects": [{"ActorID": 1, "BuffID": 291, "Stack": 1, "Timer": -0.1, "isOwner": false}],
  "Heading": -1.5,
  "ID": 1,
  "IsCasting1": 0,
  "IsCasting2": 0,
  "IsTargetable": true,
  "Job": 0,
  "Level": 100,
  "MaxCP": 0,
  "MaxGP": 0,
  "MaxHP": 200,
  "MaxMP": 0,
  "ModelStatus": 0,
  "MonsterType": 4,
  "NPCTargetID": 0,
  "Name": "Boss",
  "OwnerID": 0,
  "PCTargetID": 0,
  "PosX": 100,
  "PosY": 100,
  "PosZ": 0,
  "Radius": 5,
  "Status": 191,
  "TargetID": 0,
  "TransformationId": 0,
  "Type": 2,
  "WeaponId": 0,
  "WorldID": 0,
}

verify("covers all fifteen pinned built-in registrations", () => {
  equal(Codec.eventTypes->Array.length, 15)
  equal(examples->Array.map(kind)->Set.fromArray, Codec.eventTypes->Set.fromArray)
})

examples->Array.forEach(input =>
  verify("preserves the " ++ kind(input) ++ " payload for both object and JSON inputs", () => {
    event(parse(input), input)
    event(parse(encode(input)), input)
  })
)

verify("validates nested combatant/effect data and retains explicit null target state", () => {
  let input = {
    "Entries": Null.null,
    "Focus": Null.null,
    "Hover": Null.null,
    "Target": target,
    "TargetOfTarget": Null.null,
    "type": "EnmityTargetData",
  }
  event(parse(input), input)
  let effect = at(target["Effects"], 0)
  invalid(merge(input, {"Target": merge(target, {"Effects": [merge(effect, {"Stack": "1"})]})}))
  invalid(merge(input, {"Target": merge(target, {"ID": "00000001"})}))
})

verify("keeps source strings, booleans and nullable data distinct", () => {
  invalid({"inACTCombat": true, "inGameCombat": "false", "type": "InCombat"})
  invalid({"Combatant": dict{}, "Encounter": dict{}, "isActive": false, "type": "CombatData"})
  invalid({"type": "GameVersion"})
})

verify("preserves an unknown online status code without accepting an invented label", () => {
  let payload = {
    "rawStatus": 255,
    "status": "Unknown",
    "target": 268435457,
    "type": "OnlineStatusChanged",
  }
  event(parse(payload), payload)
  invalid(merge(payload, {"status": "AFK"}))
  invalid(merge(payload, {"rawStatus": 17}))
})

verify(
  "retains extensions and opaque version-specific gauge data without inventing job fields",
  () => {
    let input = {
      "BaseObject": {"version": "debug"},
      "Data": {"FutureField": [1, 2], "OathGauge": 50},
      "Job": 19,
      "RawData": Array.fromInitializer(~length=8, _ => 0),
      "future": "preserved",
      "type": "JobGaugeChanged",
    }
    event(parse(input), input)
    invalid(merge(input, {"RawData": [256]}))
    invalid(merge(input, {"Data": [50]}))
  },
)

verify("preserves signed 64-bit identifiers from JSON source tokens", () => {
  let input =
    encode(party)
    ->String.replace("\"partyId\":0", "\"partyId\":9223372036854775807")
    ->String.replace("\"contentId\":0", "\"contentId\":-9223372036854775808")
  partial(
    parse(input),
    {
      "event": {
        "party": [{"contentId": "-9223372036854775808"}],
        "partyInfo": {"partyId": "9223372036854775807"},
      },
      "kind": "event",
    },
  )
})

verify("rejects party members that cannot come from the pinned party reader", () => {
  let member = at(members(party), 0)
  let patch = fields => merge(party, {"party": [merge(member, fields)]})
  [
    Replay.raw({"id": "10000002"}),
    Replay.raw({"flags": 254}),
    Replay.raw({"job": -1}),
    Replay.raw({"level": 256}),
    Replay.raw({"partyType": "AllianceG"}),
    Replay.raw({"worldId": 65536}),
  ]->Array.forEach(fields => invalid(patch(fields)))
  partial(
    parse(patch(Replay.raw({"flags": 255}))),
    {
      "event": {"party": [{"flags": 255}]},
      "kind": "event",
    },
  )
})

verify("rejects unrecoverably rounded objects and out-of-range source integers", () => {
  let patch = id => merge(party, {"partyInfo": merge(partyInfo(party), {"partyId": id})})
  invalid(patch(maxSafeInteger +. 1.0))
  invalid(patch("9223372036854775808"))
  invalid(patch("not-an-integer"))
})

verify("does not relabel an explicit floating-point token as a 64-bit integer", () => {
  partial(
    parse(`{"type":"BroadcastMessage","source":"fixture","msg":1e20}`),
    {
      "event": {"msg": 1e20},
      "kind": "event",
    },
  )
})

verify("rejects non-JSON extension values without mutating the input", () => {
  let input = {"inACTCombat": true, "inGameCombat": false, "invalid": nan, "type": "InCombat"}
  invalid(input)
  equal(Float.isNaN(input["invalid"]), true)
  equal(input["inACTCombat"], true)
})

verify("reports cyclic object payloads as invalid instead of throwing", () => {
  let msg = Dict.make()
  msg->Dict.set("self", Replay.raw(msg))
  invalid({"msg": msg, "source": "fixture", "type": "BroadcastMessage"})
  let shared = {"value": 1}
  partial(
    parse({"msg": [shared, shared], "source": "fixture", "type": "BroadcastMessage"}),
    {
      "kind": "event",
    },
  )
})

verify("rejects a key Zod would silently discard instead of reporting lossless parsing", () => {
  let input = `{"type":"BroadcastMessage","source":"fixture","msg":{"__proto__":{"value":1}}}`
  equal(parse(input), {"kind": "invalid", "reason": "Cyclic payload or unsupported __proto__ key"})
})

verify("distinguishes unknown events from malformed known payloads", () => {
  equal(parse({"type": "FutureEvent", "value": 1}), {"kind": "ignored"})
  invalid({"msg": Null.null, "source": Null.null, "type": "BroadcastMessage"})
  invalid({"inACTCombat": true, "type": "InCombat"})
  invalid("{bad json")
  invalid(dict{})
})
