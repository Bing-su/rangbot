import type { pilotOutput } from "$src/engine/pilot/pilot-output";

export interface EncounterRegistration {
  id: string;
  encounter: unknown;
  catalogs: { en: string; ko: string };
  descriptionKey: string;
  // A new host source owns fresh pilot state for this encounter.
  pilot?: ((sourceId: string) => ReturnType<typeof pilotOutput.connect>) | undefined;
}
