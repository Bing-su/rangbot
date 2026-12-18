let settings: EncounterSettings.definition = {
  titleKey: "title",
  options: [
    Select({
      id: "escelonsFall",
      labelKey: "escelon.label",
      descriptionKey: "escelon.description",
      defaultValue: "none",
      choices: [
        {value: "none", labelKey: "escelon.none", descriptionKey: "escelon.none.description"},
        {value: "dpsIn", labelKey: "escelon.dpsIn", descriptionKey: "escelon.dpsIn.description"},
        {
          value: "supportFirst",
          labelKey: "escelon.supportFirst",
          descriptionKey: "escelon.supportFirst.description",
        },
        {
          value: "dpsFirst",
          labelKey: "escelon.dpsFirst",
          descriptionKey: "escelon.dpsFirst.description",
        },
      ],
    }),
  ],
}
