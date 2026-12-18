open EncounterSettings

let settings: EncounterSettings.definition = {
  titleKey: "title",
  options: [
    Select({
      id: "demonTabletRotation",
      labelKey: "tabletRotation",
      defaultValue: "none",
      choices: [
        {value: "none", labelKey: "tabletRotationBehind"},
        {value: "optimization", labelKey: "tabletRotationAround"},
      ],
    }),
    Select({
      id: "deadStarsVengefulDirection",
      labelKey: "vengefulStrategy",
      defaultValue: "direction",
      choices: [
        {
          value: "direction",
          labelKey: "vengefulDirection",
          descriptionKey: "vengefulDirectionExample",
        },
        {value: "waymark", labelKey: "vengefulMarker", descriptionKey: "vengefulMarkerExample"},
        {value: "both", labelKey: "vengefulBoth", descriptionKey: "vengefulBothExample"},
      ],
    }),
    Select({
      id: "imitationRainStrategy",
      labelKey: "marbleRainStrategy",
      defaultValue: "cross",
      choices: [
        {value: "cross", labelKey: "marbleCrossStrategy"},
        {value: "ice", labelKey: "marbleIceStrategy"},
      ],
    }),
    Select({
      id: "magitaurDaggers",
      labelKey: "magitaurDaggers",
      defaultValue: "none",
      choices: [
        {value: "none", labelKey: "magitaurDaggersPattern"},
        {value: "bap", labelKey: "magitaurDaggersBap"},
      ],
    }),
  ],
}
