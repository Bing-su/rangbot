export interface EncounterRegistration {
  id: string;
  encounter: unknown;
  catalogs: { en: string; ko: string };
  descriptionKey: string;
}
