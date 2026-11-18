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

type Settings = typeof settings;
export type Definition = EncounterDefinition<State, never, Settings>;
export type Triggers = EncounterTriggers<State, never, Settings>;
export type Trigger<Capture extends SharedState = SharedState> = EncounterTrigger<
  State,
  Capture,
  Settings
>;

export type R4sOptions = ContentOptionValues<Settings>;
