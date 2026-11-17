import { type ContentSettingsDefinition, createContentOptionsReader } from "$src/content/api";

const settings = {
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

const readOptions = createContentOptionsReader("dt-trial-zoraal-ja-ex", settings);
type Priority = ReturnType<typeof readOptions>["chasmVollokPriority"];

export { type Priority, readOptions, settings };
