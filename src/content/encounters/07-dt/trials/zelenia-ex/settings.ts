import type { ContentOptionValues, ContentSettingsDefinition } from "$src/content/api";

export const settings = {
  titleKey: "title",
  options: [
    {
      id: "escelonsFall",
      kind: "select",
      labelKey: "escelon.label",
      descriptionKey: "escelon.description",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "escelon.none", descriptionKey: "escelon.none.description" },
        { value: "dpsIn", labelKey: "escelon.dpsIn", descriptionKey: "escelon.dpsIn.description" },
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
    },
  ],
} as const satisfies ContentSettingsDefinition;

export type Settings = typeof settings;

export type Strategy = ContentOptionValues<Settings>["escelonsFall"];
