import { type ContentSettingsDefinition, createContentOptionsReader } from "$src/content/api";

const settings = {
  titleKey: "title",
  options: [
    {
      id: "gazeOrbStrat",
      kind: "select",
      labelKey: "gaze.label",
      descriptionKey: "gaze.description",
      defaultValue: "tank",
      choices: [
        { value: "tank", labelKey: "gaze.tank" },
        { value: "1", labelKey: "gaze.1" },
        { value: "2", labelKey: "gaze.2" },
        { value: "3", labelKey: "gaze.3" },
        { value: "4", labelKey: "gaze.4" },
      ],
    },
    {
      id: "addPhaseStrat",
      kind: "select",
      labelKey: "adds.label",
      descriptionKey: "adds.description",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "adds.none" },
        { value: "1", labelKey: "adds.1" },
        { value: "2", labelKey: "adds.2" },
        { value: "3", labelKey: "adds.3" },
        { value: "4", labelKey: "adds.4" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

const readOptions = createContentOptionsReader("dt-trial-enuo-ex", settings);

export { readOptions, settings };
