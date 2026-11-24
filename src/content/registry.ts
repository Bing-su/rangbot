import { isEncounterFactory } from "./compile-encounter";
import { loadEncounterAssets } from "./encounter-assets";
import type { EncounterRegistration } from "./registration";

// Field encounters use the same discovery path; a sibling KDL timeline is optional.
const encounters = import.meta.glob<unknown>("./encounters/**/encounter.ts", {
    eager: true,
    import: "encounter",
  }),
  register = (path: string, prepare: unknown): EncounterRegistration => {
    if (!isEncounterFactory(prepare)) {
      throw new Error(`Expected an encounter exported with defineEncounter: ${path}`);
    }
    const directory = path.slice(0, path.lastIndexOf("/"));
    const registration = prepare(loadEncounterAssets(directory));
    return { ...registration, navigationPath: directory.slice("./encounters/".length).split("/") };
  },
  registry = Object.entries(encounters).map(([path, prepare]) => register(path, prepare));

export { registry };
