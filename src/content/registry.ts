import { compileEncounter } from "./compile-encounter";
import type { EncounterRegistration } from "./registration";

// Field encounters use the same discovery path; a sibling KDL timeline is optional.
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

export { registry };
