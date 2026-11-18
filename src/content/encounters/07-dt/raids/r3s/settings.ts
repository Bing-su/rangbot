import type { ContentSettingsDefinition } from "$src/content/api";

export const settings = {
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
