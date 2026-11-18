import type {
  ContentOptionValues,
  ContentSettingsDefinition,
  EncounterDefinition,
  EncounterTriggers,
} from "$src/content/api";

import type { State } from "./state";

export const settings = {
  titleKey: "title",
  options: [
    {
      id: "teleportent",
      kind: "select",
      labelKey: "teleportent.label",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "teleportent.none" },
        { value: "clockwise", labelKey: "teleportent.clockwise" },
        { value: "filipino", labelKey: "teleportent.filipino" },
      ],
    },
    {
      id: "forsaken",
      kind: "select",
      labelKey: "forsaken.label",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "forsaken.none" },
        { value: "kroxy-rinon", labelKey: "forsaken.kroxy-rinon" },
        { value: "abba", labelKey: "forsaken.abba" },
        { value: "bowtie", labelKey: "forsaken.bowtie" },
      ],
    },
    {
      id: "boa",
      kind: "select",
      labelKey: "boa.label",
      defaultValue: "sg3k",
      choices: [
        { value: "sg3k", labelKey: "boa.sg3k" },
        { value: "lb3", labelKey: "boa.lb3" },
        { value: "none", labelKey: "boa.none" },
      ],
    },
    {
      id: "accretion",
      kind: "select",
      labelKey: "accretion.label",
      defaultValue: "role",
      choices: [
        { value: "role", labelKey: "accretion.role" },
        { value: "line", labelKey: "accretion.line" },
      ],
    },
    {
      id: "blackHole",
      kind: "select",
      labelKey: "blackHole.label",
      defaultValue: "none",
      choices: [
        { value: "none", labelKey: "blackHole.none" },
        { value: "dsa", labelKey: "blackHole.dsa" },
        { value: "sda", labelKey: "blackHole.sda" },
        { value: "modified", labelKey: "blackHole.modified" },
      ],
    },
    {
      id: "blackHoleTether",
      kind: "select",
      labelKey: "blackHoleTether.label",
      defaultValue: "true",
      choices: [
        { value: "true", labelKey: "blackHoleTether.true" },
        { value: "clock", labelKey: "blackHoleTether.clock" },
      ],
    },
  ],
} as const satisfies ContentSettingsDefinition;

type Settings = typeof settings;
export type Definition = EncounterDefinition<State, never, Settings>;
export type Triggers = EncounterTriggers<State, never, Settings>;

export type DancingMadOptions = ContentOptionValues<Settings>;
