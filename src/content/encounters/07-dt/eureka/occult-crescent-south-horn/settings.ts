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
        {
          value: "direction",
          labelKey: "vengefulDirection",
          descriptionKey: "vengefulDirectionExample",
        },
        { value: "waymark", labelKey: "vengefulMarker", descriptionKey: "vengefulMarkerExample" },
        { value: "both", labelKey: "vengefulBoth", descriptionKey: "vengefulBothExample" },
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

type Settings = typeof settings;
export type Definition = EncounterDefinition<State, never, Settings>;
export type Triggers = EncounterTriggers<State, never, Settings>;
export type Trigger<Capture extends SharedState = SharedState> = EncounterTrigger<
  State,
  Capture,
  Settings
>;
export type ImitationRainStrategy = ContentOptionValues<Settings>["imitationRainStrategy"];

export type VengefulDirection = ContentOptionValues<Settings>["deadStarsVengefulDirection"];
