import { parse } from "smol-toml";
import { z } from "zod";

const text = z.string().nonempty(),
  translation = z.union([text, z.tuple([text]).rest(text)]),
  dictionary = z.record(text, translation),
  schema = z.strictObject({
    logText: dictionary.default({}),
    messages: dictionary.default({}),
    settings: z.record(text, text).default({}),
    names: dictionary.default({}),
    terms: z.record(text, text).default({}),
    timeline: z
      .record(text, z.union([z.string(), z.tuple([z.string()]).rest(z.string())]))
      .default({}),
  });

type Catalog = z.infer<typeof schema>;
type Catalogs = { en: Catalog; ko: Catalog };
type CatalogSources = { en: string; ko: string };

const read = (source: string): Catalog => schema.parse(parse(source)),
  readCatalogs = (sources: CatalogSources): Catalogs => ({
    en: read(sources.en),
    ko: read(sources.ko),
  }),
  expandReferences = (source: string, lookup: (key: string) => string): string => {
    const expanded = source.replace(/\$t\(([^)]*)\)/g, (_token, raw: string) => {
      const reference = raw.trim();
      if (!/^(?:terms|global)\.[^(),]+$/.test(reference)) {
        throw new Error(`Invalid term reference: ${reference}`);
      }
      return lookup(reference.replace(/^terms\./, ""));
    });
    if (expanded.includes("$t(")) {
      throw new Error("Unresolved term reference");
    }
    return expanded;
  },
  resolveTerms = (catalog: Catalog) => {
    const resolved = new Map<string, string>(),
      visiting = new Set<string>(),
      visit = (key: string): string => {
        const existing = resolved.get(key);
        if (existing !== undefined) {
          return existing;
        }
        if (visiting.has(key)) {
          throw new Error(`Circular term reference: ${[...visiting, key].join(" -> ")}`);
        }
        const message =
            key.startsWith("global.") && Object.hasOwn(catalog.messages, key)
              ? catalog.messages[key]
              : undefined,
          messageText = typeof message === "string" ? message : message?.[0],
          source = Object.hasOwn(catalog.terms, key) ? catalog.terms[key] : messageText;
        if (source === undefined) {
          throw new Error(`Missing term reference: ${key}`);
        }
        visiting.add(key);
        const value = expandReferences(source, visit);
        visiting.delete(key);
        resolved.set(key, value);
        return value;
      };
    for (const key of Object.keys(catalog.terms)) {
      visit(key);
    }
    return {
      lookup: visit,
      resolve: (source: string) => expandReferences(source, visit),
    };
  },
  contentCatalog = { read, resolveTerms };

export { contentCatalog, readCatalogs };
export type { Catalog, Catalogs, CatalogSources };
