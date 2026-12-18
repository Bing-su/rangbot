open EncounterSettings

let settings: EncounterSettings.definition = {
  titleKey: "title",
  options: [
    Select({
      id: "sinboundRotate",
      labelKey: "sinboundRotate",
      defaultValue: "aacc",
      choices: [
        {value: "aacc", labelKey: "alwaysAway"},
        {value: "addposonly", labelKey: "addPositionOnly"},
      ],
    }),
    Select({
      id: "ultimateRel",
      labelKey: "ultimateRel",
      defaultValue: "yNorthDPSEast",
      choices: [
        {value: "yNorthDPSEast", labelKey: "yNorth"},
        {value: "none", labelKey: "debuffOnly"},
      ],
    }),
    Select({
      id: "apoc",
      labelKey: "apoc",
      defaultValue: "dpsNE-CW",
      choices: [
        {value: "dpsNE-CW", labelKey: "apocRoleSides"},
        {value: "none", labelKey: "apocBothSides"},
      ],
    }),
    Select({
      id: "darklit",
      labelKey: "darklit",
      defaultValue: "healerPlantNW",
      choices: [
        {value: "healerPlantNW", labelKey: "darklitHealerNW"},
        {value: "none", labelKey: "darklitTowerOrBait"},
      ],
    }),
    Select({
      id: "ct",
      labelKey: "ct",
      defaultValue: "earlyPopSouth",
      choices: [
        {value: "earlyPopSouth", labelKey: "ctEarlyPopSouth"},
        {value: "none", labelKey: "ctDebuffsOnly"},
      ],
    }),
  ],
}
