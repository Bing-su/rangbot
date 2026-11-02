import encounterRouter from "../engine/encounter-router";
import type EncounterRegistration from "./registration";

// Only encounter index modules opt into live registration; previews have no index.
const modules = import.meta.glob<EncounterRegistration>("./encounters/**/index.ts", {
    eager: true,
    import: "default",
  }),
  registry = Object.values(modules);

// Validate all candidates before selection so duplicate IDs cannot hide in inactive content.
encounterRouter.create(
  registry.map(({ encounter, id }) => ({ encounter, id })),
  "content-registry",
);

export default registry;
