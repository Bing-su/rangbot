import type { ContentSettings } from "$src/settings/content-options";

export interface EncounterRegistration {
  id: string;
  zoneIds: readonly string[];
  encounter: unknown;
  catalogs: { en: string; ko: string };
  descriptionKey: string;
  settings?: ContentSettings;
  navigationPath?: readonly string[];
}
