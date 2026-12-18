open EncounterSettings

let basic: choice = {
  value: "none",
  labelKey: "basic.label",
  descriptionKey: "basic.description",
}

let settings: definition = {
  titleKey: "title",
  groups: [{id: "doorboss", labelKey: "doorboss"}, {id: "second", labelKey: "second"}],
  options: [
    Select({
      id: "curtainCallStrat",
      groupId: "doorboss",
      labelKey: "curtain.label",
      descriptionKey: "curtain.description",
      defaultValue: "none",
      choices: [
        basic,
        {value: "ns", labelKey: "curtain.ns", descriptionKey: "curtain.ns.description"},
      ],
    }),
    Toggle({
      id: "uptimeKnockbackStrat",
      groupId: "doorboss",
      labelKey: "knockback.label",
      descriptionKey: "knockback.description",
      defaultValue: false,
    }),
    Select({
      id: "replication2Strategy",
      groupId: "second",
      labelKey: "replication2.label",
      defaultValue: "none",
      choices: [
        basic,
        {value: "dn", labelKey: "dn", descriptionKey: "replication2.dn"},
        {value: "banana", labelKey: "banana", descriptionKey: "replication2.banana"},
        {value: "nukemaru", labelKey: "nukemaru", descriptionKey: "replication2.nukemaru"},
      ],
    }),
    Select({
      id: "replication4Strategy",
      groupId: "second",
      labelKey: "replication4.label",
      defaultValue: "none",
      choices: [
        basic,
        {value: "dn", labelKey: "dn", descriptionKey: "replication4.dn"},
        {value: "em", labelKey: "em", descriptionKey: "replication4.em"},
        {value: "caro", labelKey: "caro", descriptionKey: "replication4.caro"},
        {value: "nukemaru", labelKey: "nukemaru", descriptionKey: "replication4.nukemaru"},
      ],
    }),
    Select({
      id: "portentStrategy",
      groupId: "second",
      labelKey: "portent.label",
      defaultValue: "none",
      choices: [
        basic,
        {value: "dn", labelKey: "dn", descriptionKey: "portent.dn"},
        {value: "zenith", labelKey: "zenith", descriptionKey: "portent.zenith"},
        {value: "nukemaru", labelKey: "nukemaru", descriptionKey: "portent.nukemaru"},
      ],
    }),
  ],
}
