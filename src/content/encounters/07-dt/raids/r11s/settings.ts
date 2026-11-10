import { type ContentSettingsDefinition, createContentOptionsReader } from "$src/content/api";

export const r11sSettings = {
  titleKey: "title",
  options: [
    {
      id: "majesticMeteowrathTetherDir",
      kind: "select",
      labelKey: "tether.label",
      descriptionKey: "tether.description",
      defaultValue: "cw",
      choices: [
        { value: "cw", labelKey: "cw" },
        { value: "ccw", labelKey: "ccw" },
      ],
    },
    {
      id: "twoWayFireballBaitDir",
      kind: "select",
      labelKey: "fireball.label",
      descriptionKey: "fireball.description",
      defaultValue: "ew",
      choices: [
        { value: "ew", labelKey: "ew" },
        { value: "ns", labelKey: "ns" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

export const readR11sOptions = createContentOptionsReader("dt-raid-r11s", r11sSettings);
