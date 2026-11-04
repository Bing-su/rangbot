import { verifyContent } from "$src/engine/authoring/verify-content";
import { content } from "$src/engine/content";
import { router as encounterRouter } from "$src/engine/encounter-router";

import { compileEncounter } from "./compile-encounter";
import type { EncounterRegistration } from "./registration";

const definitions = import.meta.glob<Parameters<typeof compileEncounter>[0]>(
    "./encounters/**/encounter.ts",
    {
      eager: true,
      import: "encounter",
    },
  ),
  files = import.meta.glob<string>("./encounters/**/{en.toml,ko.toml,timeline.kdl}", {
    eager: true,
    import: "default",
    query: "?raw",
  }),
  readCatalog = (directory: string, locale: "en" | "ko") => {
    const path = `${directory}/${locale}.toml`,
      source = files[path];
    if (source === undefined) {
      throw new Error(`Missing encounter catalog: ${path}`);
    }
    return source;
  },
  register = (
    path: string,
    definition: Parameters<typeof compileEncounter>[0],
  ): EncounterRegistration => {
    const directory = path.slice(0, path.lastIndexOf("/"));
    return compileEncounter(definition, files[`${directory}/timeline.kdl`], {
      en: readCatalog(directory, "en"),
      ko: readCatalog(directory, "ko"),
    });
  },
  registry = Object.entries(definitions).map(([path, definition]) => register(path, definition));

// Validate inactive content too, before the host can select a territory.
encounterRouter.create(
  registry.map(({ encounter, id }) => ({ encounter, id })),
  "content-registry",
);
await Promise.all(
  registry.map(async ({ catalogs, encounter, id }) => {
    const missing = await verifyContent.inspect(encounter, catalogs);
    if (missing.en.length + missing.ko.length > 0) {
      throw new Error(`Missing encounter messages for ${id}: ${JSON.stringify(missing)}`);
    }
    const mismatches = content.inspectParameters(catalogs);
    if (mismatches.length > 0) {
      throw new Error(`Inconsistent message arguments for ${id}: ${JSON.stringify(mismatches)}`);
    }
  }),
);

export { registry };
