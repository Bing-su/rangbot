import type { ContentSettingsDefinition, EncounterTrigger, SharedState } from "$src/content/api";

import type { State } from "./state";

export const settings = {
  titleKey: "title",
  options: [
    {
      id: "engravement1DropTower",
      kind: "select",
      labelKey: "engravement",
      defaultValue: "tower",
      choices: [
        { value: "tetherbase", labelKey: "tetherbase" },
        { value: "quadrant", labelKey: "quadrant" },
        { value: "clockwise", labelKey: "clockwise" },
        { value: "tower", labelKey: "tower" },
      ],
    },
    {
      id: "classicalConceptsPairOrder",
      kind: "select",
      labelKey: "classical",
      defaultValue: "shapeAndDebuff",
      choices: [
        { value: "xsct", labelKey: "xsct" },
        { value: "cxts", labelKey: "cxts" },
        { value: "ctsx", labelKey: "ctsx" },
        { value: "ctxs", labelKey: "ctxs" },
        { value: "tcxs", labelKey: "tcxs" },
        { value: "shapeAndDebuff", labelKey: "shapeAndDebuff" },
      ],
    },
    {
      id: "classicalConcepts2ActualNoFlip",
      kind: "boolean",
      labelKey: "noFlip",
      defaultValue: false,
    },
    {
      id: "pangenesisFirstTower",
      kind: "select",
      labelKey: "pangenesis",
      defaultValue: "agnostic",
      choices: [
        { value: "agnostic", labelKey: "agnostic" },
        { value: "not", labelKey: "not" },
        { value: "one", labelKey: "one" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

export type Settings = typeof settings;
export type Trigger<Capture extends SharedState = SharedState> = EncounterTrigger<
  State,
  Capture,
  Settings
>;
