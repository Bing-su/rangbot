open EncounterDefinition

let boss = "Servomechanical Chimera 14X"
let cast = castFrom(boss)
let outThenIn = authoredAlert("outThenIn", ~options={speechKey: "global.outThenInSpeech"})
let inThenOut = authoredAlert("inThenOut", ~options={speechKey: "global.inThenOutSpeech"})

let personalTether = (id, tetherId, source, alert) =>
  bindTether({
    id,
    eventKind: Tether,
    match: {id: One(tetherId), source},
    condition: isTarget,
    alert,
  })

let delayedCast = (id, abilityId, alert) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: One(abilityId), source: boss},
    delayMs: Fixed(2000.0),
    alert,
  })

let encounter = OrthosFloor.restarting(
  ~id="ew-deep-dungeon-eureka-orthos-41-50",
  ~zoneId="44F",
  [
    onCast(
      "elbow-drop",
      {abilityId: One("8198"), source: "Orthos Bergthurs"},
      callout("global.goFront"),
    ),
    onCast("quake", {abilityId: One("7ED6"), source: "Orthos Acheron"}, interruptOrOut()),
    onCast(
      "bloody-puddle",
      {abilityId: One("7ECC"), source: "Orthos Kelpie"},
      callout("global.getOut"),
    ),
    onCast("sickly-sneeze", {abilityId: One("7ED9"), source: "Orthos Goobbue"}, getBehind()),
    onCast(
      "explosion",
      {abilityId: One("7EC4"), source: "Orthos Gelato"},
      callout("global.getOut"),
    ),
    onCast("abyssal-cry", {abilityId: One("7ED3"), source: "Orthos Hoarhound"}, breakLineOfSight()),
    cast("leftbreathed-thunder", One("7C75"), goRight()),
    cast("rightbreathed-cold", One("7C77"), goLeft()),
    cast("songs-ice-thunder", One("7C6B"), castAlert(outThenIn)),
    cast("songs-thunder-ice", One("7C6C"), castAlert(inThenOut)),
    personalTether("chimera-tether", "0039", boss, authoredAlert("awayFromBoss")),
    delayedCast("cold-thunder", "7C6F", outThenIn),
    delayedCast("thunderous-cold", "7C70", inThenOut),
    personalTether(
      "cacophony-tether",
      "0011",
      "Cacophony",
      authoredAlert("orbOnYou", ~options={severity: Info}),
    ),
  ],
)
