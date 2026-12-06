import type { ContentSettingsDefinition } from "$src/content/api";

export const settings = {
  titleKey: "topTitle",
  groups: [{ id: "omega", labelKey: "omegaVersion" }],
  options: [
    {
      id: "staffSwordDodge",
      kind: "select",
      groupId: "omega",
      labelKey: "staffSwordDodge",
      defaultValue: "far",
      choices: [
        { value: "far", labelKey: "dodgeFar" },
        { value: "mid", labelKey: "dodgeMid" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;
