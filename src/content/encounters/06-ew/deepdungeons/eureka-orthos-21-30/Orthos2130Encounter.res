open EncounterDefinition

let tiamat = castFrom("Tiamat's Clone")

let encounter = casts(
  ~id="ew-deep-dungeon-eureka-orthos-21-30",
  ~zoneId="44D",
  [
    onCast(
      "swinge",
      {abilityId: One("7EA5"), source: "Lesser Orthos Dragon"},
      callout("global.awayFromFront"),
    ),
    onCast(
      "electromagnetism",
      {abilityId: One("7E9D"), source: "Orthoknight"},
      callout("global.getOut"),
    ),
    onCast(
      "scythe-tail",
      {abilityId: One("7EAC"), source: "Orthos Vanara"},
      callout("global.getOut"),
    ),
    onCast("diamondback", {abilityId: One("7EAF"), source: "Orthoshelled Dragon"}, interrupt()),
    onCast(
      "cold-gaze",
      {abilityId: One("7EAB"), source: "Orthos Brobinyak"},
      callout("global.awayFromFront"),
    ),
    tiamat("dark-wyrmwing", One("7C65"), callout("getMiddle")),
    tiamat("dark-wyrmtail", One("7C63"), callout("global.sides")),
    bindMarker({
      id: "whei-morn",
      eventKind: HeadMarker,
      match: {markerId: One("00C5")},
      condition: isTarget,
      alert: authoredAlert("chasingPuddles"),
    }),
  ],
)
