open EncounterSettings

let settings: EncounterSettings.definition = {
  titleKey: "title",
  options: [
    Select({
      id: "teleportent",
      labelKey: "teleportent.label",
      defaultValue: "none",
      choices: [
        {value: "none", labelKey: "teleportent.none"},
        {value: "clockwise", labelKey: "teleportent.clockwise"},
        {value: "filipino", labelKey: "teleportent.filipino"},
      ],
    }),
    Select({
      id: "forsaken",
      labelKey: "forsaken.label",
      defaultValue: "none",
      choices: [
        {value: "none", labelKey: "forsaken.none"},
        {value: "kroxy-rinon", labelKey: "forsaken.kroxy-rinon"},
        {value: "abba", labelKey: "forsaken.abba"},
        {value: "bowtie", labelKey: "forsaken.bowtie"},
      ],
    }),
    Select({
      id: "boa",
      labelKey: "boa.label",
      defaultValue: "sg3k",
      choices: [
        {value: "sg3k", labelKey: "boa.sg3k"},
        {value: "lb3", labelKey: "boa.lb3"},
        {value: "none", labelKey: "boa.none"},
      ],
    }),
    Select({
      id: "accretion",
      labelKey: "accretion.label",
      defaultValue: "role",
      choices: [
        {value: "role", labelKey: "accretion.role"},
        {value: "line", labelKey: "accretion.line"},
      ],
    }),
    Select({
      id: "blackHole",
      labelKey: "blackHole.label",
      defaultValue: "none",
      choices: [
        {value: "none", labelKey: "blackHole.none"},
        {value: "dsa", labelKey: "blackHole.dsa"},
        {value: "sda", labelKey: "blackHole.sda"},
        {value: "modified", labelKey: "blackHole.modified"},
      ],
    }),
    Select({
      id: "blackHoleTether",
      labelKey: "blackHoleTether.label",
      defaultValue: "true",
      choices: [
        {value: "true", labelKey: "blackHoleTether.true"},
        {value: "clock", labelKey: "blackHoleTether.clock"},
      ],
    }),
  ],
}
