/* oxlint-disable unicorn/no-array-sort -- Sort only newly allocated placeholder arrays; the runtime targets ES2022. */
import englishJobs from "$src/resources/ffxiv/game-data/jobs/global-en.json";
import koreanJobs from "$src/resources/ffxiv/game-data/jobs/kr-ko.json";
import { josa } from "es-hangul";
import { createInstance } from "i18next";
import { parse } from "smol-toml";
import { z } from "zod";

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
  text = z.string().nonempty(),
  translation = z.union([text, z.tuple([text]).rest(text)]),
  dictionary = z.record(text, translation),
  catalog = z.strictObject({
    logText: dictionary.default({}),
    messages: dictionary,
    names: dictionary.default({}),
  }),
  readCatalog = (source: string) => catalog.parse(parse(source)),
  // Sort a fresh array so reordered placeholders, e.g. target then direction, compare equally.
  parameters = (message: string) =>
    [
      ...new Set(
        [...message.matchAll(/\{\{\s*-?\s*(?<parameter>[^},]+)(?:,[^}]*)?\}\}/g)].map(
          (match) => match.groups?.parameter?.trim() ?? "",
        ),
      ),
    ].sort(),
  displayDictionary = (entries: z.infer<typeof dictionary>) =>
    Object.fromEntries(
      Object.entries(entries).map(([key, value]) => {
        if (typeof value === "string") {
          return [key, value] as const;
        }
        const [first] = value;
        return [key, first] as const;
      }),
    ),
  // Unknown log language checks declared names only; it does not infer a language or use display fallback.
  inspectParameters = (catalogs: { en: string; ko: string }) => {
    const english = readCatalog(catalogs.en),
      korean = readCatalog(catalogs.ko),
      baseline = displayDictionary(english.messages);
    return Object.entries({ en: english, ko: korean }).flatMap(([locale, entries]) =>
      Object.entries(entries.messages).flatMap(([key, value]) => {
        const source = baseline[key];
        if (source === undefined) {
          return [];
        }
        // The first English alternative defines the interpolation contract.
        const expected = parameters(source);
        return [value].flat().flatMap((message, alternative) => {
          const actual = parameters(message);
          if (JSON.stringify(actual) === JSON.stringify(expected)) {
            return [];
          }
          return [{ actual, alternative, expected, key, locale }];
        });
      }),
    );
  },
  matchesName = (
    catalogs: Readonly<Record<string, ReturnType<typeof readCatalog>>>,
    englishName: string,
    { candidate, logLanguage }: { candidate: string; logLanguage: string },
  ) =>
    Object.entries(catalogs)
      .filter(([language]) => logLanguage === "unknown" || language === logLanguage)
      .some(([, entries]) => {
        const names = entries.names[englishName];
        if (typeof names === "string") {
          return names === candidate;
        }
        return names?.includes(candidate) ?? false;
      }),
  jobLabels = (rows: typeof englishJobs.rows) =>
    Object.fromEntries(
      rows.filter(({ name }) => name !== "").map(({ id, name }) => [`job.${id}`, name]),
    ),
  jobLabelCatalogs = { en: jobLabels(englishJobs.rows), ko: jobLabels(koreanJobs.rows) },
  hasJobLabel = (id: number): boolean => Object.hasOwn(jobLabelCatalogs.en, `job.${id}`),
  createContentI18n = async (language: string, catalogs: { en: string; ko: string }) => {
    const instance = createInstance(),
      english = readCatalog(catalogs.en),
      korean = readCatalog(catalogs.ko);
    await instance.init({
      fallbackLng: "en",
      interpolation: { escapeValue: false },
      keySeparator: false,
      lng: language,
      nsSeparator: false,
      resources: {
        en: {
          names: displayDictionary(english.names),
          translation: { ...jobLabelCatalogs.en, ...displayDictionary(english.messages) },
        },
        ko: {
          names: displayDictionary(korean.names),
          translation: { ...jobLabelCatalogs.ko, ...displayDictionary(korean.messages) },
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
    return instance;
  },
  translateContent = (
    instance: Awaited<ReturnType<typeof createContentI18n>>,
    key: string,
    options: {
      language?: string;
      namespace?: "translation" | "names";
      values?: Record<string, number | string> | undefined;
    } = {},
  ) => {
    const language = options.language ?? instance.language,
      namespace = options.namespace ?? "translation",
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
    if (instance.exists(key, { lng: language, ns: namespace })) {
      const result = instance.t(key, {
        lng: language,
        missingInterpolationHandler,
        ns: namespace,
        // The i18next runtime forwards replacement options to nested calls; retain missing-value reporting there too.
        replace: { ...values, lng: language, ns: namespace, missingInterpolationHandler },
        returnDetails: true,
      });
      // Zero missing values is the only successful interpolation outcome.
      if (missingParameters.size > 0) {
        return {
          key,
          kind: "missing" as const,
          language: result.usedLng,
          namespace,
          parameters: [...missingParameters],
          reason: "parameters" as const,
        };
      }
      return { kind: "translated" as const, language: result.usedLng, text: result.res };
    }
    return { key, kind: "missing" as const };
  },
  content = {
    createI18n: createContentI18n,
    hasJobLabel,
    inspectParameters,
    matchesName,
    parameters,
    readCatalog,
    translate: translateContent,
  };

export { content };
