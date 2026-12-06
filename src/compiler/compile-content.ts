import { freeze } from "immer";

import { content } from "../engine/content";
import type { Catalog, Catalogs } from "../engine/content-catalog";
import type { CompiledTimeline } from "../engine/timeline/timeline-document";
import { resolveTimelineTranslations } from "./timeline-translations";

export interface CompiledContent {
  readonly catalogs: Catalogs;
  readonly messageContract: Record<string, string[]>;
  readonly timeline: CompiledTimeline | undefined;
}

function mergeCatalog(catalog: Catalog, global: Catalog, language: keyof Catalogs): Catalog {
  for (const [section, entries] of Object.entries(catalog)) {
    const reserved = Object.keys(entries).find((key) => key.startsWith("global."));
    if (reserved !== undefined) {
      throw new Error(
        `Encounter catalog uses reserved global prefix: ${language}/${section}/${reserved}`,
      );
    }
  }
  const messages = { ...catalog.messages };
  const terms = { ...catalog.terms };
  for (const [key, message] of Object.entries(global.messages)) {
    messages[`global.${key}`] = message;
  }
  for (const [key, term] of Object.entries(global.terms)) {
    if (Object.hasOwn(global.messages, key)) {
      throw new Error(`Global message and term share a public key: ${language}/${key}`);
    }
    terms[`global.${key}`] = term;
  }
  return { ...catalog, messages, terms };
}

export function mergeCatalogs(local: Catalogs, globals: Catalogs): Catalogs {
  return freeze(
    {
      en: mergeCatalog(local.en, globals.en, "en"),
      ko: mergeCatalog(local.ko, globals.ko, "ko"),
    },
    true,
  );
}

export function compileMergedContent(catalogs: Catalogs, timeline?: string): CompiledContent {
  return {
    catalogs,
    messageContract: content.messageContract(catalogs),
    timeline:
      timeline === undefined
        ? undefined
        : resolveTimelineTranslations(timeline, [catalogs.en, catalogs.ko]),
  };
}

export function compileContent(
  local: Catalogs,
  globals: Catalogs,
  timeline?: string,
): CompiledContent {
  return compileMergedContent(mergeCatalogs(local, globals), timeline);
}
