import { isEncounterFactory } from "./compile-encounter";
import type { EncounterRegistration } from "./registration";

// Field encounters use the same discovery path; a sibling KDL timeline is optional.
const encounters = import.meta.glob<unknown>("./encounters/**/encounter.ts", {
    eager: true,
    import: "encounter",
  }),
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
  register = (path: string, prepare: unknown): EncounterRegistration => {
    if (!isEncounterFactory(prepare)) {
      throw new Error(`Expected an encounter exported with defineEncounter: ${path}`);
    }
    const directory = path.slice(0, path.lastIndexOf("/"));
    const registration = prepare(files[`${directory}/timeline.kdl`], {
      en: readCatalog(directory, "en"),
      ko: readCatalog(directory, "ko"),
    });
    return { ...registration, navigationPath: directory.slice("./encounters/".length).split("/") };
  },
  registry = Object.entries(encounters).map(([path, prepare]) => register(path, prepare));

export { registry };
