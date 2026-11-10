import { type ContentSettingsDefinition, createContentOptionsReader } from "$src/content/api";

const basic = {
  value: "none",
  labelKey: "basic.label",
  descriptionKey: "basic.description",
} as const;

export const r12sSettings = {
  titleKey: "title",
  groups: [
    { id: "doorboss", labelKey: "doorboss" },
    { id: "second", labelKey: "second" },
  ],
  options: [
    {
      id: "curtainCallStrat",
      kind: "select",
      groupId: "doorboss",
      labelKey: "curtain.label",
      descriptionKey: "curtain.description",
      defaultValue: "none",
      choices: [
        basic,
        { value: "ns", labelKey: "curtain.ns", descriptionKey: "curtain.ns.description" },
      ],
    },
    {
      id: "uptimeKnockbackStrat",
      kind: "boolean",
      groupId: "doorboss",
      labelKey: "knockback.label",
      descriptionKey: "knockback.description",
      defaultValue: false,
    },
    {
      id: "replication2Strategy",
      kind: "select",
      groupId: "second",
      labelKey: "replication2.label",
      defaultValue: "none",
      choices: [
        basic,
        { value: "dn", labelKey: "dn", descriptionKey: "replication2.dn" },
        {
          value: "banana",
          labelKey: "banana",
          descriptionKey: "replication2.banana",
        },
        {
          value: "nukemaru",
          labelKey: "nukemaru",
          descriptionKey: "replication2.nukemaru",
        },
      ],
    },
    {
      id: "replication4Strategy",
      kind: "select",
      groupId: "second",
      labelKey: "replication4.label",
      defaultValue: "none",
      choices: [
        basic,
        { value: "dn", labelKey: "dn", descriptionKey: "replication4.dn" },
        { value: "em", labelKey: "em", descriptionKey: "replication4.em" },
        { value: "caro", labelKey: "caro", descriptionKey: "replication4.caro" },
        { value: "nukemaru", labelKey: "nukemaru", descriptionKey: "replication4.nukemaru" },
      ],
    },
    {
      id: "portentStrategy",
      kind: "select",
      groupId: "second",
      labelKey: "portent.label",
      defaultValue: "none",
      choices: [
        basic,
        { value: "dn", labelKey: "dn", descriptionKey: "portent.dn" },
        { value: "zenith", labelKey: "zenith", descriptionKey: "portent.zenith" },
        { value: "nukemaru", labelKey: "nukemaru", descriptionKey: "portent.nukemaru" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

export const readR12sOptions = createContentOptionsReader("dt-raid-r12s", r12sSettings);
