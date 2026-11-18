import type {
  ContentSettingsDefinition,
  EncounterDefinition,
  EncounterTriggers,
} from "$src/content/api";

import type { State } from "./state";

export const settings = {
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

type Settings = typeof settings;

type Groups = { phaseTransition: "StartsUsing" | "ActionEffect" };
export type Definition = EncounterDefinition<State, Groups, Settings>;
export type Triggers = EncounterTriggers<State, Groups, Settings>;
