import { encounterFactorySchema } from "./compile-encounter";
import { loadEncounterAssets } from "./encounter-assets";
import type { EncounterRegistration } from "./registration";

// oxlint-disable-next-line anti-slop/no-unknown-parameters -- Validate the export discovered by Vite before loading its assets.
function registerEncounter(path: string, input: unknown): EncounterRegistration {
  const factory = encounterFactorySchema.safeParse(input);
  if (!factory.success) {
    throw new Error(`Expected an encounter exported with defineEncounter: ${path}`);
  }
  const directory = path.slice(0, path.lastIndexOf("/"));
  const registration = factory.data(loadEncounterAssets(directory));
  return Object.assign({}, registration, {
    navigationPath: directory.slice("./encounters/".length).split("/"),
  });
}

// Field encounters use the same discovery path; a sibling KDL timeline is optional.
const encounters = import.meta.glob<unknown>("./encounters/**/encounter.ts", {
  eager: true,
  import: "encounter",
});
const registry = Object.entries(encounters).map(([path, input]) => registerEncounter(path, input));

export { registerEncounter, registry };
