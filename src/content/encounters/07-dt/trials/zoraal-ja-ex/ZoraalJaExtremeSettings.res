let settings: EncounterSettings.definition = {
  titleKey: "title",
  options: [
    Select({
      id: "chasmVollokPriority",
      labelKey: "chasm.label",
      descriptionKey: "chasm.description",
      defaultValue: "inside",
      choices: [
        {value: "inside", labelKey: "chasm.inside"},
        {value: "northSouth", labelKey: "chasm.northSouth"},
        {value: "north", labelKey: "chasm.north"},
        {value: "south", labelKey: "chasm.south"},
      ],
    }),
  ],
}
