open EncounterDefinition

type state = {criticalEncounter: Null.t<string>}
type director = {data0: string}
type announcement = {event: director}

let names =
  [
    (0x39b, "manyMouthsToFeed"),
    (0x398, "doubledTrouble"),
    (0x397, "quarriedAway"),
    (0x39a, "forbiddenFolios"),
    (0x3b9, "cursedResurgence"),
    (0x3bf, "imbalancedDiet"),
    (0x3ca, "webOfTerror"),
    (0x3c0, "aBeastUnleashed"),
    (0x3a8, "darkArtistry"),
    (0x390, "familiarTactics"),
    (0x3ba, "appallingBehavior"),
    (0x3cc, "tinyTerror"),
    (0x3a9, "lostOnTheWind"),
    (0x3bc, "aheadOfTheCompetition"),
    (0x3cb, "acceptNoImitators"),
    // The two Forked Tower Magic difficulties report the same IDs.
    (0x389, "twoHeadedAevis"),
    (0x38d, "lowerVestibule"),
    (0x38a, "swordDancer"),
    (0x38e, "centralMezzanine"),
    (0x38b, "necrophobia"),
    (0x38f, "upperVeil"),
    (0x38c, "theIndex"),
  ]
  ->Array.map(((id, name)) => (Int.toFloat(id), name))
  ->Map.fromArray

let encounter = define({
  id: "dt-eureka-occult-crescent-north-horn",
  zoneId: Zone("542"),
  initialState: () => {criticalEncounter: Null.null},
  triggers: [
    bindActorControl({
      id: "critical-encounter",
      eventKind: ActorControl,
      match: {command: One("80000014")},
      updateState: ({event}: announcement) => {
        let name = names->Map.get(Float.parseInt(event.data0, ~radix=16))
        {criticalEncounter: Null.fromOption(name)}
      },
    }),
  ],
})
