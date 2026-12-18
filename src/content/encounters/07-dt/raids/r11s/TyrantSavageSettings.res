open EncounterSettings

let settings: EncounterSettings.definition = {
  titleKey: "title",
  options: [
    Select({
      id: "majesticMeteowrathTetherDir",
      labelKey: "tether.label",
      descriptionKey: "tether.description",
      defaultValue: "cw",
      choices: [{value: "cw", labelKey: "cw"}, {value: "ccw", labelKey: "ccw"}],
    }),
    Select({
      id: "twoWayFireballBaitDir",
      labelKey: "fireball.label",
      descriptionKey: "fireball.description",
      defaultValue: "ew",
      choices: [{value: "ew", labelKey: "ew"}, {value: "ns", labelKey: "ns"}],
    }),
  ],
}
