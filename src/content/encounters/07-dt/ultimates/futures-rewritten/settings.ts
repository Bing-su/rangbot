import type {
  ContentOptionValues,
  ContentSettingsDefinition,
  EncounterDefinition,
  EncounterTrigger,
  EncounterTriggers,
  SharedState,
} from "$src/content/api";

import type { State } from "./state";

export const settings = {
  titleKey: "title",
  options: [
    {
      id: "sinboundRotate",
      kind: "select",
      labelKey: "sinboundRotate",
      defaultValue: "aacc",
      choices: [
        { value: "aacc", labelKey: "alwaysAway" },
        { value: "addposonly", labelKey: "addPositionOnly" },
      ],
    },
    {
      id: "ultimateRel",
      kind: "select",
      labelKey: "ultimateRel",
      defaultValue: "yNorthDPSEast",
      choices: [
        { value: "yNorthDPSEast", labelKey: "yNorth" },
        { value: "none", labelKey: "debuffOnly" },
      ],
    },
    {
      id: "apoc",
      kind: "select",
      labelKey: "apoc",
      defaultValue: "dpsNE-CW",
      choices: [
        { value: "dpsNE-CW", labelKey: "apocRoleSides" },
        { value: "none", labelKey: "apocBothSides" },
      ],
    },
    {
      id: "darklit",
      kind: "select",
      labelKey: "darklit",
      defaultValue: "healerPlantNW",
      choices: [
        { value: "healerPlantNW", labelKey: "darklitHealerNW" },
        { value: "none", labelKey: "darklitTowerOrBait" },
      ],
    },
    {
      id: "ct",
      kind: "select",
      labelKey: "ct",
      defaultValue: "earlyPopSouth",
      choices: [
        { value: "earlyPopSouth", labelKey: "ctEarlyPopSouth" },
        { value: "none", labelKey: "ctDebuffsOnly" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

type Settings = typeof settings;
export type Definition = EncounterDefinition<State, never, Settings>;
export type Triggers = EncounterTriggers<State, never, Settings>;
export type Trigger = EncounterTrigger<State, SharedState, Settings>;

export type CrystallizeStrategy = ContentOptionValues<Settings>["ct"];
