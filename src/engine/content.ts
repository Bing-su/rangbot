/* oxlint-disable unicorn/no-array-sort -- Sort only newly allocated placeholder arrays; the runtime targets ES2022. */
import englishJobs from "$src/resources/ffxiv/game-data/jobs/global-en.json";
import koreanJobs from "$src/resources/ffxiv/game-data/jobs/kr-ko.json";
import { josa } from "es-hangul";
import { escapeRegExp } from "es-toolkit";
import { createInstance } from "i18next";
import { z } from "zod";

import { type Catalog, contentCatalog } from "./content-catalog";
import { translationRules } from "./translation-rules";

type MessageOptions = {
  language?: string;
  values?: Record<string, number | string> | undefined;
};
type Catalogs = { en: Catalog; ko: Catalog };

type MessageAnalysis = {
  catalogs: Catalogs;
  keys: Map<"en" | "ko", readonly string[]>;
  references: Map<string, readonly string[]>;
  parameters: Map<string, readonly string[]>;
};

// Authoring is synchronous; use the runtime's nesting parser without loading resources or a backend.
const referenceParser = createInstance(
  { initAsync: false, lng: "en", resources: {} },
  (error: unknown) => {
    if (error !== undefined && error !== null) {
      throw new Error("Could not initialize the message reference parser", { cause: error });
    }
  },
);

const josaPairs = [
    "이/가",
    "을/를",
    "은/는",
    "으로/로",
    "와/과",
    "이나/나",
    "이란/란",
    "아/야",
    "이랑/랑",
    "이에요/예요",
    "으로서/로서",
    "으로써/로써",
    "으로부터/로부터",
    "이라/라",
  ] satisfies readonly Parameters<typeof josa>[1][],
  jobLabels = (rows: typeof englishJobs.rows) =>
    Object.fromEntries(
      rows.filter(({ name }) => name !== "").map(({ id, name }) => [`job.${id}`, name]),
    ),
  jobLabelCatalogs = { en: jobLabels(englishJobs.rows), ko: jobLabels(koreanJobs.rows) },
  hasJobLabel = (id: number): boolean => Object.hasOwn(jobLabelCatalogs.en, `job.${id}`),
  readCatalog = contentCatalog.read,
  displayLocale = (language: string) =>
    language === "ko" || language.startsWith("ko-") ? "ko" : "en",
  prepareCatalog = (catalog: Catalog) => {
    const { resolve } = contentCatalog.resolveTerms(catalog),
      rules = (section: "names" | "timeline") =>
        translationRules.prepare(Object.entries(catalog[section]), section, resolve);
    return {
      names: rules("names"),
      resolve,
      timeline: rules("timeline"),
      timelineTemplates: new Map<string, ReturnType<typeof translationRules.replace>>(),
    };
  },
  prepared = new WeakMap<Catalog, ReturnType<typeof prepareCatalog>>(),
  catalogRules = (catalog: Catalog) => {
    let result = prepared.get(catalog);
    if (result === undefined) {
      result = prepareCatalog(catalog);
      prepared.set(catalog, result);
    }
    return result;
  },
  namePattern = (catalog: Catalog, source: string): string | undefined => {
    const current = catalogRules(catalog);
    const result = translationRules.replace(source, current.names);
    if (!result.matched) {
      return undefined;
    }
    translationRules.wholePattern(result.text);
    return result.text;
  },
  // Sort a fresh array so reordered placeholders, e.g. target then direction, compare equally.
  parameters = (message: string) =>
    [
      ...new Set(
        [...message.matchAll(/\{\{\s*-?\s*(?<parameter>[^},]+)(?:,[^}]*)?\}\}/g)].map(
          (match) => match.groups?.parameter?.trim() ?? "",
        ),
      ),
    ].sort(),
  displayDictionary = (entries: Catalog["messages"]) =>
    Object.fromEntries(
      Object.entries(entries).map(([key, value]) => {
        if (typeof value === "string") {
          return [key, value] as const;
        }
        const [first] = value;
        return [key, first] as const;
      }),
    ),
  expandMessageTerms = (catalog: Catalog, message: string): string =>
    message.replace(/\$t\(\s*(terms\.[^(),]+|global\.[^(),]+)\s*\)/g, (reference, key: string) => {
      if (key.startsWith("global.") && !Object.hasOwn(catalog.terms, key.trim())) {
        return reference;
      }
      return catalogRules(catalog).resolve(reference);
    }),
  referenceOptions = z.strictObject({
    applyPostProcessor: z.literal(false).optional(),
    lng: z.string().optional(),
    ns: z.literal("translation").optional(),
  }),
  messageDefinition = (catalogs: Catalogs, requested: "en" | "ko", key: string) => {
    for (const locale of [requested, "en"] as const) {
      const messages = catalogs[locale].messages,
        value = Object.hasOwn(messages, key) ? messages[key] : undefined;
      if (value !== undefined) {
        return { locale, value };
      }
      const jobs = jobLabelCatalogs[locale],
        job = Object.hasOwn(jobs, key) ? jobs[key] : undefined;
      if (job !== undefined) {
        return { locale, value: job };
      }
    }
    return undefined;
  },
  createMessageAnalysis = (catalogs: Catalogs): MessageAnalysis => ({
    catalogs,
    keys: new Map(),
    references: new Map(),
    parameters: new Map(),
  }),
  referenceKeys = (analysis: MessageAnalysis, locale: "en" | "ko", key: string) => {
    if (!key.includes("{{")) {
      return [key];
    }
    const identity = `${locale}/${key}`;
    let matches = analysis.references.get(identity);
    if (matches === undefined) {
      let keys = analysis.keys.get(locale);
      if (keys === undefined) {
        keys = Object.keys({
          ...jobLabelCatalogs.en,
          ...analysis.catalogs.en.messages,
          ...analysis.catalogs[locale].messages,
        });
        analysis.keys.set(locale, keys);
      }
      const pattern = new RegExp(
        `^${key
          .split(/\{\{[^}]+\}\}/)
          .map(escapeRegExp)
          .join(".*")}$`,
      );
      matches = keys.filter((candidate) => pattern.test(candidate));
      if (matches.length === 0) {
        throw new Error(`Missing message reference: ${locale}/${key}`);
      }
      analysis.references.set(identity, matches);
    }
    return matches;
  },
  templateParameters = (
    analysis: MessageAnalysis,
    locale: "en" | "ko",
    message: string,
    visiting = new Set<string>(),
  ): string[] => {
    const templateKey = `${locale}/${message}`;
    const cached = analysis.parameters.get(templateKey);
    if (cached !== undefined) {
      return [...cached];
    }
    const { catalogs } = analysis;
    const expanded = expandMessageTerms(catalogs[locale], message),
      required = new Set(parameters(expanded));
    referenceParser.services.interpolator.nest(
      expanded,
      (nestedKey: unknown, rawOptions: unknown) => {
        const key = z.string().parse(nestedKey),
          options = referenceOptions.parse(rawOptions),
          requested = options.lng === undefined ? locale : displayLocale(options.lng);
        // Include every catalog branch so a dynamic child cannot hide required values until rendering.
        const keys = referenceKeys(analysis, requested, key);
        for (const referenceKey of keys) {
          const definition = messageDefinition(catalogs, requested, referenceKey);
          if (definition === undefined) {
            throw new Error(`Missing message reference: ${requested}/${referenceKey}`);
          }
          const identity = `${definition.locale}/${referenceKey}`;
          if (visiting.has(identity)) {
            throw new Error(`Circular message reference: ${[...visiting, identity].join(" -> ")}`);
          }
          for (const [index, alternative] of [definition.value].flat().entries()) {
            const nested = templateParameters(
              analysis,
              definition.locale,
              alternative,
              new Set([...visiting, identity]),
            );
            // Validate every alternative; rendering and the argument contract use the first one.
            if (index === 0) {
              for (const parameter of nested) {
                required.add(parameter);
              }
            }
          }
        }
        return "reference";
      },
      {},
    );
    const result = [...required].sort();
    // Cache only completed validation; missing references and cycles must still throw.
    analysis.parameters.set(templateKey, result);
    return [...result];
  },
  parametersForMessage = (analysis: MessageAnalysis, key: string): string[] => {
    const { catalogs } = analysis;
    const value = Object.hasOwn(catalogs.en.messages, key) ? catalogs.en.messages[key] : undefined,
      first = typeof value === "string" ? value : value?.[0];
    return first === undefined
      ? []
      : templateParameters(analysis, "en", first, new Set([`en/${key}`]));
  },
  messageParameters = (catalogs: Catalogs, key: string): string[] =>
    parametersForMessage(createMessageAnalysis(catalogs), key),
  messageContract = (catalogs: Catalogs): Record<string, string[]> => {
    // One analysis owns one validation pass; later edits or another catalog cannot reuse stale results.
    const analysis = createMessageAnalysis(catalogs);
    return Object.fromEntries(
      Object.keys(catalogs.en.messages).map((key) => [key, parametersForMessage(analysis, key)]),
    );
  },
  inspectParameters = (catalogs: { en: string; ko: string }) => {
    const english = readCatalog(catalogs.en),
      korean = readCatalog(catalogs.ko),
      baseline = displayDictionary(english.messages),
      analysis = createMessageAnalysis({ en: english, ko: korean });
    return Object.entries({ en: english, ko: korean }).flatMap(([locale, entries]) =>
      Object.entries(entries.messages).flatMap(([key, value]) => {
        const source = baseline[key];
        if (source === undefined) {
          return [];
        }
        // The first English alternative defines the interpolation contract.
        const expected = templateParameters(analysis, "en", source, new Set([`en/${key}`]));
        return [value].flat().flatMap((message, alternative) => {
          const actual = templateParameters(
            analysis,
            displayLocale(locale),
            message,
            new Set([`${locale}/${key}`]),
          );
          if (JSON.stringify(actual) === JSON.stringify(expected)) {
            return [];
          }
          return [{ actual, alternative, expected, key, locale }];
        });
      }),
    );
  },
  displayMessages = (catalog: Catalog) =>
    Object.fromEntries(
      Object.entries(displayDictionary(catalog.messages)).map(([key, message]) => [
        key,
        expandMessageTerms(catalog, message),
      ]),
    ),
  validateMessages = (catalogs: Catalogs): void => {
    const analysis = createMessageAnalysis(catalogs);
    for (const locale of ["en", "ko"] as const) {
      for (const [key, value] of Object.entries(catalogs[locale].messages)) {
        for (const alternative of [value].flat()) {
          templateParameters(analysis, locale, alternative, new Set([`${locale}/${key}`]));
        }
      }
    }
  },
  instances = new WeakMap<
    ReturnType<typeof createInstance>,
    { en: Catalog; ko: Catalog; missingReference: boolean }
  >(),
  createContentI18n = async (language: string, catalogs: { en: string; ko: string }) => {
    const instance = createInstance(),
      english = readCatalog(catalogs.en),
      korean = readCatalog(catalogs.ko),
      state = { en: english, ko: korean, missingReference: false };
    catalogRules(english);
    catalogRules(korean);
    await instance.init({
      fallbackLng: "en",
      interpolation: { escapeValue: false },
      keySeparator: false,
      lng: language,
      nsSeparator: false,
      parseMissingKeyHandler: (_key, defaultValue) => {
        if (defaultValue === undefined) {
          state.missingReference = true;
        }
        return defaultValue ?? "";
      },
      resources: {
        en: {
          translation: {
            ...jobLabelCatalogs.en,
            ...displayMessages(english),
          },
        },
        ko: {
          translation: {
            ...jobLabelCatalogs.ko,
            ...displayMessages(korean),
          },
        },
      },
    });
    // Encode the pair in the formatter name so interpolation values cannot override it.
    for (const pair of josaPairs) {
      instance.services.formatter?.add(`josa-${pair}`, (value: unknown) => {
        if (typeof value === "string") {
          return josa(value, pair);
        }
        return typeof value === "number" ? String(value) : "";
      });
    }
    validateMessages(state);
    instances.set(instance, state);
    return instance;
  },
  renderContent = (
    instance: Awaited<ReturnType<typeof createContentI18n>>,
    key: string,
    options: MessageOptions,
    template?: string,
  ) => {
    const state = instances.get(instance);
    if (state === undefined) {
      throw new Error("Translation requires a content i18next instance");
    }
    state.missingReference = false;
    const language = options.language ?? instance.language,
      namespace = template === undefined ? "translation" : "timeline",
      // Nested translations may mutate replacement values, so copy them first.
      values = { ...options.values },
      missingParameters = new Set<string>(),
      missingInterpolationHandler = (_text: string, match: unknown) => {
        if (Array.isArray(match)) {
          const captures: readonly unknown[] = match,
            [, parameter] = captures;
          if (typeof parameter === "string") {
            missingParameters.add(parameter.replace(/,.*/, "").trim());
          }
        }
        return "";
      };
    if (template !== undefined || instance.exists(key, { lng: language, ns: namespace })) {
      const result = instance.t(key, {
        ...(template === undefined ? {} : { defaultValue: template }),
        lng: language,
        missingInterpolationHandler,
        ns: namespace,
        // The i18next runtime forwards replacement options to nested calls; retain missing-value reporting there too.
        replace: { ...values, lng: language, ns: namespace, missingInterpolationHandler },
        returnDetails: true,
      });
      if (instances.get(instance)?.missingReference === true) {
        return { kind: "missing" as const, key, language, namespace, reason: "reference" as const };
      }
      // Zero missing values is the only successful interpolation outcome.
      if (missingParameters.size > 0) {
        return {
          key,
          kind: "missing" as const,
          language: template === undefined ? result.usedLng : language,
          namespace,
          parameters: [...missingParameters],
          reason: "parameters" as const,
        };
      }
      return {
        kind: "translated" as const,
        language: template === undefined ? result.usedLng : language,
        text: result.res,
      };
    }
    return { key, kind: "missing" as const };
  },
  translateContent = (
    instance: Awaited<ReturnType<typeof createContentI18n>>,
    key: string,
    options: MessageOptions = {},
  ) => renderContent(instance, key, options),
  timelineText = (catalog: Catalog, source: string) =>
    translationRules.replace(source, catalogRules(catalog).timeline),
  translateTimeline = (
    instance: ReturnType<typeof createInstance>,
    source: string,
    { language = instance.language, values }: MessageOptions = {},
  ) => {
    const catalogs = instances.get(instance);
    if (catalogs === undefined) {
      throw new Error("Timeline translation requires a content i18next instance");
    }
    const locale = displayLocale(language),
      catalog = catalogs[locale],
      { timeline, timelineTemplates } = catalogRules(catalog);
    let result = timelineTemplates.get(source);
    if (result === undefined) {
      result = translationRules.replace(source, timeline);
      timelineTemplates.set(source, result);
    }
    return renderContent(
      instance,
      source,
      { language: result.matched ? locale : "en", values },
      result.text,
    );
  },
  inspectRules = (catalog: Catalog, section: "timeline" | "names", inputs: readonly string[]) =>
    translationRules.inspect(inputs, catalogRules(catalog)[section]),
  content = {
    createI18n: createContentI18n,
    hasJobLabel,
    inspectParameters,
    namePattern,
    inspectRules,
    messageParameters,
    messageContract,
    readCatalog,
    term: (catalog: Catalog, key: string): string =>
      contentCatalog.resolveTerms(catalog).lookup(key),
    writeCatalog: contentCatalog.write,
    translate: translateContent,
    translateTimeline,
    timelineText,
  };

export { content };
