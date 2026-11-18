import type { ContentOptionValues, ContentSettingsDefinition } from "$src/content/api";

export const settings = {
  titleKey: "title",
  options: [
    {
      id: "chasmVollokPriority",
      kind: "select",
      labelKey: "chasm.label",
      descriptionKey: "chasm.description",
      defaultValue: "inside",
      choices: [
        { value: "inside", labelKey: "chasm.inside" },
        { value: "northSouth", labelKey: "chasm.northSouth" },
        { value: "north", labelKey: "chasm.north" },
        { value: "south", labelKey: "chasm.south" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

export type Settings = typeof settings;

export type Priority = ContentOptionValues<Settings>["chasmVollokPriority"];
