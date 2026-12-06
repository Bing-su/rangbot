import type { ContentOptionValues, ContentSettingsDefinition } from "$src/content/api";

export const settings = {
  titleKey: "title",
  options: [
    {
      id: "stackOrder",
      kind: "select",
      labelKey: "stackOrder.label",
      descriptionKey: "stackOrder.description",
      defaultValue: "meleeRolesPartners",
      choices: [
        { value: "meleeRolesPartners", labelKey: "stackOrder.meleeRolesPartners" },
        { value: "rolesPartners", labelKey: "stackOrder.rolesPartners" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

export type Settings = typeof settings;
export type StackOrder = ContentOptionValues<Settings>["stackOrder"];
