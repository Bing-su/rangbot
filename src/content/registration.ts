export interface EncounterRegistration {
  id: string;
  zoneIds: readonly string[];
  encounter: unknown;
  catalogs: { en: string; ko: string };
  descriptionKey: string;
}
