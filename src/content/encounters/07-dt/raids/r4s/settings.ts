import { type ContentSettingsDefinition, createContentOptionsReader } from "$src/content/api";

export const r4sSettings = {
  titleKey: "title",
  options: [
    {
      id: "sunrise",
      kind: "select",
      labelKey: "sunrise",
      descriptionKey: "sunriseDescription",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "none" },
        { value: "snakePrio", labelKey: "snakePrio" },
      ],
    },
    {
      id: "sunriseUptime",
      kind: "boolean",
      labelKey: "sunriseUptime",
      descriptionKey: "sunriseUptimeDescription",
      defaultValue: false,
    },
    {
      id: "ionCluster",
      kind: "select",
      labelKey: "ionCluster",
      descriptionKey: "ionClusterDescription",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "none" },
        { value: "DN", labelKey: "dn" },
      ],
    },
    {
      id: "witchHunt",
      kind: "select",
      labelKey: "witchHunt",
      descriptionKey: "witchHuntDescription",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "none" },
        { value: "DN", labelKey: "dn" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

export const readR4sOptions = createContentOptionsReader("dt-raid-r4s", r4sSettings);
