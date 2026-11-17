import { type ContentSettingsDefinition, createContentOptionsReader } from "$src/content/api";

const settings = {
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

const readOptions = createContentOptionsReader("dt-trial-zelenia-ex", settings);
type Strategy = ReturnType<typeof readOptions>["escelonsFall"];

export { type Strategy, readOptions, settings };
