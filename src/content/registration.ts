import type { Catalogs } from "$src/engine/content-catalog";
import type { ContentSettings } from "$src/settings/content-options";

export interface EncounterRegistration {
  id: string;
  zoneIds: readonly string[];
  encounter: unknown;
  catalogs: Catalogs;
  descriptionKey: string;
  settings?: ContentSettings;
  navigationPath?: readonly string[];
}
