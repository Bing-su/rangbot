import { type ContentSettingsDefinition, createContentOptionsReader } from "$src/content/api";

export const southHornSettings = {
  titleKey: "title",
  options: [
    {
      id: "demonTabletRotation",
      kind: "select",
      labelKey: "tabletRotation",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "tabletRotationBehind" },
        { value: "optimization", labelKey: "tabletRotationAround" },
      ],
    },
    {
      id: "deadStarsVengefulDirection",
      kind: "select",
      labelKey: "vengefulStrategy",
      defaultValue: "direction",
      choices: [
        { value: "direction", labelKey: "vengefulDirection" },
        { value: "waymark", labelKey: "vengefulMarker" },
        { value: "both", labelKey: "vengefulBoth" },
      ],
    },
    {
      id: "imitationRainStrategy",
      kind: "select",
      labelKey: "marbleRainStrategy",
      defaultValue: "cross",
      choices: [
        { value: "cross", labelKey: "marbleCrossStrategy" },
        { value: "ice", labelKey: "marbleIceStrategy" },
      ],
    },
    {
      id: "magitaurDaggers",
      kind: "select",
      labelKey: "magitaurDaggers",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "magitaurDaggersPattern" },
        { value: "bap", labelKey: "magitaurDaggersBap" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

export const readSouthHornOptions = createContentOptionsReader(
  "dt-eureka-occult-crescent-south-horn",
  southHornSettings,
);
