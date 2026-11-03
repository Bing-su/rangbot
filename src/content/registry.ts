import { verifyContent } from "$src/engine/authoring/verify-content";
import { router as encounterRouter } from "$src/engine/encounter-router";

import type { EncounterDefinition } from "./authoring";
import type { EncounterRegistration } from "./registration";
import { resolveTimelineLogText } from "./timeline-log-text";

const definitions = import.meta.glob<EncounterDefinition>("./encounters/**/encounter.ts", {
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
  register = (path: string, definition: EncounterDefinition): EncounterRegistration => {
    const directory = path.slice(0, path.lastIndexOf("/")),
      timeline = files[`${directory}/timeline.kdl`],
      catalogs = { en: readCatalog(directory, "en"), ko: readCatalog(directory, "ko") },
      triggers = definition.triggers ?? [],
      triggerIds = new Set(triggers.map(({ id }) => id));
    if (triggerIds.size !== triggers.length || triggers.some(({ id }) => id.trim() === "")) {
      throw new Error(`Encounter trigger IDs must be nonempty and unique: ${path}`);
    }
    if (timeline === undefined && triggers.length > 0) {
      throw new Error(`Timeline cues require timeline.kdl: ${path}`);
    }
    return {
      catalogs,
      descriptionKey: "app.liveDescription",
      encounter: {
        ...(timeline === undefined
          ? { entries: [] }
          : { timeline: resolveTimelineLogText(timeline, catalogs) }),
        timelineTriggers: triggers.map(({ on, alert }) =>
          Object.assign({}, alert, { beforeMs: on.beforeMs ?? 0, entryId: on.eventId }),
        ),
        zoneId: definition.zoneId,
      },
      id: definition.id,
    };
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
  }),
);

export { registry };
