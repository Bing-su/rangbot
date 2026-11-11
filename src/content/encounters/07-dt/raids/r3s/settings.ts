import { type ContentSettingsDefinition, createContentOptionsReader } from "$src/content/api";

export const r3sSettings = {
  titleKey: "title",
  options: [
    {
      id: "barbarousBarrageKnockback",
      kind: "select",
      labelKey: "knockback",
      descriptionKey: "description",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "none" },
        { value: "first", labelKey: "first" },
        { value: "two", labelKey: "two" },
        { value: "all", labelKey: "all" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;
export const readR3sOptions = createContentOptionsReader("dt-raid-r3s", r3sSettings);
