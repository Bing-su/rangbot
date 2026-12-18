open ZodSchema
open LogCodecFields

type coordinates = {dataFlag: int, x: raw, y: raw, z: raw}
let distinctPartyMembers = members =>
  members->Array.map(HexFields.hexKey)->Set.fromArray->Set.size == members->Array.length
let isUnavailable = coordinate =>
  switch Type.Classify.classify(coordinate) {
  | String("") => true
  | _ => false
  }
let networkTime = LogWireFields.networkTime
let parsedTime = LogWireFields.parsedTime
let matchingAbilityCoordinates = (event: coordinates) => {
  let coordinates = [event.x, event.y, event.z]
  event.dataFlag == 0
    ? coordinates->Array.every(isUnavailable)
    : coordinates->Array.every(coordinate => !isUnavailable(coordinate))
}

let rawHex = text()->matchText(HexFields.hexDigits)
let id = LogHexSchema.field(rawHex->clone, 0)
let actorId = LogHexSchema.field(rawHex->clone, 8)
let uppercaseHex = rawHex->transform(String.toUpperCase)
let canonicalId = LogHexSchema.field(uppercaseHex->clone, 0)
let canonicalActorId = LogHexSchema.field(uppercaseHex->clone, 8)
let effectWord = text()->matchText(/^[0-9a-f]{0,8}$/i)
let effectSlot: t<raw> = strict({
  "flags": effectWord,
  "value": effectWord,
})->readonly
let actionResource: t<raw> = union([
  variant(finiteNumber()->integral->nonnegativeFloat),
  variant(literal("")),
])
let actionCoordinate: t<raw> = union([variant(finiteNumber()->finite), variant(literal(""))])
// These values belong to one action record. Missing fields stay distinct from zero.
let actionSnapshot: t<raw> = strict({
  "currentHp": actionResource,
  "currentMp": actionResource,
  "heading": actionCoordinate,
  "maxHp": actionResource,
  "maxMp": actionResource,
  "x": actionCoordinate,
  "y": actionCoordinate,
  "z": actionCoordinate,
})->readonly
let milliseconds = finiteNumber()->finite->nonnegativeFloat
let secondsToMilliseconds =
  text()
  ->matchText(/^\d+(?:\.\d+)?$/)
  ->transform(value => toNumber(value) *. 1000.0)
  ->pipe(milliseconds)
let base = {
  "time": LogWireFields.time,
}
let zone: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "kind": literal("zone"),
      "name": text(),
      "zoneId": id,
    },
  ),
)
let cast: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "ability": text(),
      "abilityId": canonicalId,
      "castTimeMs": milliseconds,
      "x": actionCoordinate->optional,
      "y": actionCoordinate->optional,
      "z": actionCoordinate->optional,
      "heading": actionCoordinate->optional,
      "kind": literal("StartsUsing"),
      "source": text(),
      "sourceId": actorId,
      "target": text(),
      "targetId": actorId,
    },
  ),
)
let player: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "kind": literal("player"),
      "name": text()->limitText(128),
      "playerId": actorId,
    },
  ),
)
let playerStats: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "job": finiteNumber()->integral->nonnegativeFloat->maxFloat(255.0),
      "kind": literal("playerStats"),
    },
  ),
)
let gameLog: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "code": rawHex,
      "kind": literal("gameLog"),
      "text": text(),
    },
  ),
)
let headMarker: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "kind": literal("headMarker"),
      "markerId": LogHexSchema.field(uppercaseHex->clone, 4),
      "data0": text()->optional,
      "target": text(),
      "targetId": canonicalActorId,
    },
  ),
)
let abilityFields: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "ability": text(),
      "abilityId": canonicalId,
      "actionSequence": id,
      // Preserve empty words as unavailable evidence; an effect value may encode damage, healing or status data.
      "effects": effectSlot->array->length(8)->readonly,
      // Keep the producer's values, including an empty owner name and the wire rotation word.
      "metadata": strict({
        "actionAnimationId": text(),
        "actionId": text(),
        "animationLockTime": text(),
        "effectDisplayType": text(),
        "ownerId": text(),
        "ownerName": text(),
        "rotationHex": text(),
      })->readonly,
      "source": text(),
      "sourceId": actorId,
      "sourceSnapshot": actionSnapshot,
      "target": text(),
      "targetCount": finiteNumber()->integral->nonnegativeFloat,
      "targetId": LogHexSchema.field(union([variant(actorId), variant(literal(""))]), 8),
      "targetIndex": finiteNumber()->integral->nonnegativeFloat,
      "targetSnapshot": actionSnapshot,
    },
  ),
)
let ability: t<raw> = abilityFields->extend({
  "kind": literal("Ability"),
  "lineType": literal("21"),
  "messageType": literal("ActionEffect"),
})
let aoeAbility: t<raw> = abilityFields->extend({
  "kind": literal("NetworkAOEAbility"),
  "lineType": literal("22"),
  "messageType": literal("AOEActionEffect"),
})
let party: t<raw> = variant(
  strict(
    withFields(
      Dict.make(),
      base,
      {
        "kind": literal("party"),
        "partyCount": finiteNumber()->integral->minFloat(0.0)->maxFloat(24.0),
        "members": text()
        ->matchText(/^[0-9a-f]{1,8}$/i)
        ->array
        ->maxItems(24)
        ->refineMessage(distinctPartyMembers, "Party members must have distinct actor IDs"),
      },
    ),
  ),
)
let effectFields = withFields(
  Dict.make(),
  base,
  {
    "count": canonicalId,
    "effect": text(),
    "effectId": canonicalId,
    "source": text(),
    "sourceId": canonicalActorId,
    "target": text(),
    "targetId": canonicalActorId,
  },
)
let gainsEffect: t<raw> = strict(
  withFields(
    Dict.make(),
    effectFields,
    {
      "durationMs": milliseconds,
      "kind": literal("GainsEffect"),
      "sourceMaxHp": finiteNumber()->integral->nonnegativeFloat->safeInteger->nullable,
      "targetMaxHp": finiteNumber()->integral->nonnegativeFloat->safeInteger,
    },
  ),
)
let losesEffect: t<raw> = strict(
  withFields(
    Dict.make(),
    effectFields,
    {
      "kind": literal("LosesEffect"),
    },
  ),
)
let hex8 = LogHexSchema.field(text()->matchText(/^[0-9a-f]{2}$/i), 2)
let hex16 = LogHexSchema.field(text()->matchText(/^[0-9a-f]{4}$/i), 4)
let hex32 = LogHexSchema.field(text()->matchText(/^[0-9a-f]{8}$/i), 8)
// These coordinates already use the producer's log axes and heading; do not convert native packet axes again.
let positionFields = withFields(
  Dict.make(),
  base,
  {
    "heading": finiteNumber()->finite,
    "id": hex32,
    "x": finiteNumber()->finite,
    "y": finiteNumber()->finite,
    "z": finiteNumber()->finite,
  },
)
let actorMove: t<raw> = strict(
  withFields(
    Dict.make(),
    positionFields,
    {
      "kind": literal("ActorMove"),
      "lineType": literal("270"),
      "messageType": literal("270"),
      "moveType": hex16,
    },
  ),
)
let actorSetPos: t<raw> = strict(
  withFields(
    Dict.make(),
    positionFields,
    {
      "kind": literal("ActorSetPos"),
      "lineType": literal("271"),
      "messageType": literal("271"),
    },
  ),
)
let spawnNpcExtra: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "animationState": hex8,
      "id": positionFields["id"],
      "kind": literal("SpawnNpcExtra"),
      "lineType": literal("272"),
      "messageType": literal("272"),
      "parentId": positionFields["id"],
      "tetherId": hex16,
    },
  ),
)
let controlParam = LogHexSchema.field(text()->matchText(/^[0-9a-f]{1,8}$/i), 0)
let controlFields = withFields(
  Dict.make(),
  base,
  {
    "category": hex16,
    "id": positionFields["id"],
    // Category-specific parameters can contain identifiers or flags; retain their original hex representation.
    "param1": controlParam,
    "param2": controlParam,
    "param3": controlParam,
    "param4": controlParam,
  },
)
let actorControlExtra: t<raw> = strict(
  withFields(
    Dict.make(),
    controlFields,
    {
      "kind": literal("ActorControlExtra"),
      "lineType": literal("273"),
      "messageType": literal("273"),
    },
  ),
)
let actorControlSelfExtra: t<raw> = strict(
  withFields(
    Dict.make(),
    controlFields,
    {
      "kind": literal("ActorControlSelfExtra"),
      "lineType": literal("274"),
      "messageType": literal("274"),
      "param5": controlFields["param1"],
      "param6": controlFields["param1"],
    },
  ),
)
let lineRegistration: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": finiteNumber()->integral->nonnegativeFloat->maxFloat(4_294_967_295.0),
      "kind": literal("LineRegistration"),
      "lineType": literal("256"),
      "messageType": literal("256"),
      "name": text(),
      "source": text(),
      "version": finiteNumber()->integral->nonnegativeFloat->maxFloat(4_294_967_295.0),
    },
  ),
)
let mapEffect: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "flags": hex32,
      // Batched map-effect packets omit instanceContentID; blank is unavailable, not instance zero.
      "instance": LogHexSchema.field(union([variant(hex32), variant(literal(""))]), 8),
      "kind": literal("MapEffect"),
      "lineType": literal("257"),
      "location": hex8,
      "messageType": literal("257"),
    },
  ),
)
let inCombat: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "inACTCombat": boolean(),
      "inGameCombat": boolean(),
      "isACTChanged": boolean(),
      "isGameChanged": boolean(),
      "kind": literal("InCombat"),
      "lineType": literal("260"),
      "messageType": literal("260"),
    },
  ),
)
let rsvData: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "key": text(),
      "kind": literal("RSVData"),
      "lineType": literal("262"),
      "locale": text(),
      "messageType": literal("262"),
      "value": text(),
    },
  ),
)
// AbilityExtra and BattleTalk2 format UInt32 IDs with a minimum of four digits.
let wideHexId = LogHexSchema.field(text()->matchText(/^[0-9a-f]{4,8}$/i), 4)
let byte = finiteNumber()->integral->minFloat(0.0)->maxFloat(255.0)
let optionalCoordinate: t<raw> = union([variant(finiteNumber()->finite), variant(literal(""))])
let fateDirector: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "category": enumeration(["Add", "Remove", "Update"]),
      "fateId": hex32,
      "kind": literal("FateDirector"),
      "lineType": literal("258"),
      "messageType": literal("258"),
      "progress": hex32,
    },
  ),
)
let ceDirector: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "ceKey": hex8,
      "kind": literal("CEDirector"),
      "lineType": literal("259"),
      "messageType": literal("259"),
      "numPlayers": hex8,
      "popTime": hex32,
      "progress": hex8,
      "status": hex8,
      "timeRemaining": hex16,
    },
  ),
)
let startsUsingExtra: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "heading": finiteNumber()->finite,
      "id": hex16,
      "kind": literal("StartsUsingExtra"),
      "lineType": literal("263"),
      "messageType": literal("263"),
      "sourceId": hex32,
      "x": finiteNumber()->finite,
      "y": finiteNumber()->finite,
      "z": finiteNumber()->finite,
    },
  ),
)
let abilityExtra: t<raw> = variant(
  strict(
    withFields(
      Dict.make(),
      base,
      {
        "animationTargetId": hex32,
        "dataFlag": union([variant(literal(0)), variant(literal(1))]),
        "globalEffectCounter": hex32,
        "heading": finiteNumber()->finite,
        "id": wideHexId,
        "kind": literal("AbilityExtra"),
        "lineType": literal("264"),
        "messageType": literal("264"),
        "sourceId": hex32,
        "x": optionalCoordinate,
        "y": optionalCoordinate,
        "z": optionalCoordinate,
      },
    ),
  )->refineMessage(matchingAbilityCoordinates, "AbilityExtra coordinates must match dataFlag"),
)
let contentFinderSettings: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "explorerMode": byte,
      "inContentFinderContent": boolean(),
      "kind": literal("ContentFinderSettings"),
      "levelSync": byte,
      "lineType": literal("265"),
      "messageType": literal("265"),
      "minimalItemLevel": byte,
      "silenceEcho": byte,
      "unrestrictedParty": byte,
      "zoneId": controlParam,
      "zoneName": text(),
    },
  ),
)
let npcActorId = LogHexSchema.field(hex32->transform(String.toUpperCase), 8)
let npcTextId = LogHexSchema.field(hex16->transform(String.toUpperCase), 4)
let npcYell: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "kind": literal("NpcYell"),
      "lineType": literal("266"),
      "messageType": literal("266"),
      "npcId": npcActorId,
      "npcNameId": npcTextId,
      "npcYellId": npcTextId,
    },
  ),
)
let battleTalk2: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "displayMs": finiteNumber()->integral->minFloat(0.0)->maxFloat(4_294_967_295.0),
      "instance": hex32,
      "instanceContentTextId": wideHexId,
      "kind": literal("BattleTalk2"),
      "lineType": literal("267"),
      "messageType": literal("267"),
      "npcId": hex32,
      "npcNameId": wideHexId,
    },
  ),
)
let countdown: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "countdownTime": finiteNumber()->integral->minFloat(0.0)->maxFloat(65_535.0),
      "id": hex32,
      "kind": literal("Countdown"),
      "lineType": literal("268"),
      "messageType": literal("268"),
      "name": text(),
      "result": hex8,
      "worldId": hex16,
    },
  ),
)
let countdownCancel: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": hex32,
      "kind": literal("CountdownCancel"),
      "lineType": literal("269"),
      "messageType": literal("269"),
      "name": text(),
      "worldId": hex16,
    },
  ),
)
let optionalActorId = LogHexSchema.field(text()->matchText(/^[0-9a-f]*$/i), 8)
let networkCancelAbility: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": id,
      "kind": literal("NetworkCancelAbility"),
      "lineType": literal("23"),
      "messageType": literal("CancelAction"),
      "name": text(),
      "reason": text(),
      "source": text(),
      "sourceId": hex32,
    },
  ),
)
let wasDefeated: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "kind": literal("WasDefeated"),
      "lineType": literal("25"),
      "messageType": literal("Death"),
      "source": text(),
      "sourceId": optionalActorId,
      "target": text(),
      "targetId": hex32,
    },
  ),
)
let networkRaidMarker: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": hex32,
      "kind": literal("NetworkRaidMarker"),
      "lineType": literal("28"),
      "messageType": literal("WaymarkMarker"),
      "name": text(),
      "operation": text(),
      "waymark": text(),
      "x": finiteNumber()->finite,
      "y": finiteNumber()->finite,
      "z": finiteNumber()->finite,
    },
  ),
)
let networkTargetMarker: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": hex32,
      "kind": literal("NetworkTargetMarker"),
      "lineType": literal("29"),
      "messageType": literal("SignMarker"),
      "name": text(),
      "operation": text(),
      "targetId": hex32,
      "targetName": text(),
      "waymark": text(),
    },
  ),
)
let nameToggle: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": hex32,
      "kind": literal("NameToggle"),
      "lineType": literal("34"),
      "messageType": literal("NameToggle"),
      "name": text(),
      "targetId": hex32,
      "targetName": text(),
      "toggle": hex8,
    },
  ),
)
let tether: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": LogHexSchema.field(rawHex->clone, 4),
      "kind": literal("Tether"),
      "lineType": literal("35"),
      "messageType": literal("Tether"),
      "source": text(),
      "sourceId": hex32,
      "target": text(),
      "targetId": hex32,
    },
  ),
)
let map: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": rawHex,
      "kind": literal("Map"),
      "lineType": literal("40"),
      "messageType": literal("ChangeMap"),
      "placeName": text(),
      "placeNameSub": text(),
      "regionName": text(),
    },
  ),
)
let systemLogMessage: t<raw> = strict(
  withFields(
    Dict.make(),
    base,
    {
      "id": id,
      "instance": id,
      "kind": literal("SystemLogMessage"),
      "lineType": literal("41"),
      "messageType": literal("SystemLogMessage"),
      "param0": id,
      "param1": id,
      "param2": id,
    },
  ),
)
let schema: t<LogEventTypes.event> = discriminated(
  "kind",
  [
    variant(CombatantLogCodecs.networkEffectResult),
    variant(CombatantLogCodecs.networkUpdateHP),
    variant(StatusLogCodecs.statusEffect),
    variant(StatusLogCodecs.statusList3),
    variant(StatusLogCodecs.statusEffectListForay3),
    variant(PeriodicLogCodecs.networkDoT),
    variant(GaugeLogCodecs.networkGauge),
    variant(GaugeLogCodecs.limitBreak),
    variant(DirectorLogCodecs.actorControl),
    variant(zone),
    variant(cast),
    variant(player),
    variant(playerStats),
    variant(gameLog),
    variant(headMarker),
    variant(ability),
    variant(aoeAbility),
    variant(party),
    variant(gainsEffect),
    variant(losesEffect),
    variant(actorMove),
    variant(actorSetPos),
    variant(spawnNpcExtra),
    variant(actorControlExtra),
    variant(actorControlSelfExtra),
    variant(lineRegistration),
    variant(mapEffect),
    variant(inCombat),
    variant(rsvData),
    variant(fateDirector),
    variant(ceDirector),
    variant(CombatantLogCodecs.combatantMemory),
    variant(startsUsingExtra),
    variant(abilityExtra),
    variant(contentFinderSettings),
    variant(npcYell),
    variant(battleTalk2),
    variant(countdown),
    variant(countdownCancel),
    variant(CombatantLogCodecs.addedCombatant),
    variant(CombatantLogCodecs.removedCombatant),
    variant(networkCancelAbility),
    variant(wasDefeated),
    variant(networkRaidMarker),
    variant(networkTargetMarker),
    variant(nameToggle),
    variant(tether),
    variant(map),
    variant(systemLogMessage),
  ],
)
let codecs: dict<t<raw>> = dict{
  "ability": variant(ability),
  "abilityExtra": variant(abilityExtra),
  "actorControlExtra": variant(actorControlExtra),
  "actorControlSelfExtra": variant(actorControlSelfExtra),
  "actorMove": variant(actorMove),
  "actorSetPos": variant(actorSetPos),
  "addedCombatant": variant(CombatantLogCodecs.addedCombatant),
  "aoeAbility": variant(aoeAbility),
  "battleTalk2": variant(battleTalk2),
  "cast": variant(cast),
  "ceDirector": variant(ceDirector),
  "combatantMemory": variant(CombatantLogCodecs.combatantMemory),
  "contentFinderSettings": variant(contentFinderSettings),
  "countdown": variant(countdown),
  "countdownCancel": variant(countdownCancel),
  "fateDirector": variant(fateDirector),
  "gainsEffect": variant(gainsEffect),
  "gameLog": variant(gameLog),
  "headMarker": variant(headMarker),
  "inCombat": variant(inCombat),
  "lineRegistration": variant(lineRegistration),
  "losesEffect": variant(losesEffect),
  "map": variant(map),
  "mapEffect": variant(mapEffect),
  "nameToggle": variant(nameToggle),
  "networkCancelAbility": variant(networkCancelAbility),
  "networkRaidMarker": variant(networkRaidMarker),
  "networkTargetMarker": variant(networkTargetMarker),
  "networkTime": variant(networkTime),
  "npcYell": variant(npcYell),
  "parsedTime": variant(parsedTime),
  "party": variant(party),
  "player": variant(player),
  "playerStats": variant(playerStats),
  "removedCombatant": variant(CombatantLogCodecs.removedCombatant),
  "rsvData": variant(rsvData),
  "secondsToMilliseconds": variant(secondsToMilliseconds),
  "spawnNpcExtra": variant(spawnNpcExtra),
  "startsUsingExtra": variant(startsUsingExtra),
  "systemLogMessage": variant(systemLogMessage),
  "tether": variant(tether),
  "wasDefeated": variant(wasDefeated),
  "zone": variant(zone),
}
