open EncounterDefinition

type lane = {side: string, row: string}
type mapEvent = {location: string}
type mapContext = {event: mapEvent}
let albion = "Albion"
let galatea = "Galatea Magna"
let cagnazzo = "Cagnazzo"
let albionCast = castFrom(albion)
let galateaCast = castFrom(galatea)
let cagnazzoCast = castFrom(cagnazzo)
let info = {severity: Info}
let stampedeLanes = matchLocations([
  ("21", {side: "west", row: "north"}),
  ("22", {side: "west", row: "middleNorth"}),
  ("23", {side: "west", row: "middleSouth"}),
  ("24", {side: "west", row: "south"}),
  ("25", {side: "east", row: "north"}),
  ("26", {side: "east", row: "middleNorth"}),
  ("27", {side: "east", row: "middleSouth"}),
  ("28", {side: "east", row: "south"}),
])

let arenaSeal: taskCancellation = {triggerId: One("arena-seal")}

let encounter = casts(
  ~id="ew-dungeon-lapis-manalis",
  ~zoneId="449",
  [
    bindSystemLog({
      id: "arena-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: Many(["10B2", "10B3", "10B4"])},
    }),
    onCast("winds-of-winter", {abilityId: One("8011"), source: "Albus Griffin"}, aoe()),
    bindMapEffect({
      id: "stampede",
      eventKind: MapEffect,
      match: {flags: One("00020001"), location: Many(stampedeLanes.keys)},
      postRun: ({event}: mapContext) =>
        switch stampedeLanes.get(event.location) {
        | None => {}
        | Some(lane) =>
          let values = dict{"side": lane.side, "row": lane.row}
          {alerts: [authoredAlert("stampede", ~options={...info, durationMs: 8000.0, values})]}
        },
    }),
    albionCast("albions-embrace", One("7A85"), tankBuster()),
    albionCast("right-slam", One("802D"), goLeft()),
    albionCast("left-slam", One("802E"), goRight()),
    albionCast("icebreaker", One("7A81"), callout("awayFromTetheredRock", ~options=info)),
    onCast("icy-throes", {abilityId: One("7A83"), source: albion}, spread(), ~condition=isTarget),
    albionCast("roar-of-albion", One("7A84"), callout("hideBehindBoulder")),
    galateaCast("waxing-cycle", One("7A91"), callout("outThenIn", ~options=info)),
    galateaCast("waning-cycle", One("7F6E"), callout("inThenOut", ~options=info)),
    galateaCast("soul-nebula", One("7A9E"), aoe()),
    galateaCast("soul-scythe", One("7A9A"), getBehind()),
    bindEffect({
      id: "doom",
      eventKind: GainsEffect,
      match: {effectId: One("D24"), source: galatea},
      condition: canCleanse,
      alert: authoredAlert("global.esunaPlayer"),
      resolve: cleanseTarget,
    }),
    bindEffect({
      id: "glassy-eyed",
      eventKind: GainsEffect,
      match: {effectId: One("DB7"), source: galatea},
      delayMs: beforeExpiry(3000.0),
      suppressMs: Fixed(1000.0),
      task: {cancelOn: arenaSeal},
      alert: authoredAlert("global.lookAway", ~options=info),
    }),
    onActionExecution(
      "tenebrism",
      {abilityId: One("7A96"), source: galatea},
      callout("getTowers"),
      ~suppressMs=1000.0,
    ),
    galateaCast("dark-harvest", One("7A9F"), tankBuster()),
    cagnazzoCast("stygian-deluge", One("79A3"), aoe()),
    bindAbility({
      id: "body-slam-knockback",
      eventKind: StartsUsing,
      match: {abilityId: One("7992"), source: cagnazzo},
      delayMs: beforeCastEnds(5000.0),
      task: {cancelOn: arenaSeal},
      response: knockback(),
    }),
    cagnazzoCast("hydrofall", One("7A90"), stack()),
    EffectReminder.personal(
      "neap-tide",
      {effectId: One("D01")},
      spread(),
      ~leadMs=5000.0,
      ~cancelOn=arenaSeal,
    ),
    bindEffect({
      id: "spring-tide",
      eventKind: GainsEffect,
      match: {effectId: One("D00")},
      delayMs: EffectReminder.beforeExpiry(5000.0),
      task: EffectReminder.replaceOnRefresh(~cancelOn=arenaSeal, ()),
      guard: EffectReminder.isActive,
      response: stack(),
    }),
    bindTimelineCue({
      id: "tsunami",
      eventId: One("cagnazzo/surge/tsunami-25130"),
      beforeMs: 5000.0,
      alert: authoredAlert("global.bigAoe", ~options=info),
    }),
    cagnazzoCast("voidcleaver", One("7986"), aoe()),
    cagnazzoCast("void-torrent", One("798E"), tankCleave()),
  ],
)
