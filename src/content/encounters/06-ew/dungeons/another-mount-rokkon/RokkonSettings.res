open EncounterSettings
let settings: EncounterSettings.definition = {
  titleKey: "title",
  options: [
    Select({
      id: "stackOrder",
      labelKey: "stackOrder.label",
      descriptionKey: "stackOrder.description",
      defaultValue: "meleeRolesPartners",
      choices: [
        {value: "meleeRolesPartners", labelKey: "stackOrder.meleeRolesPartners"},
        {value: "rolesPartners", labelKey: "stackOrder.rolesPartners"},
      ],
    }),
  ],
}
