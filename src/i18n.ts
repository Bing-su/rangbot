import { registry } from "$src/content/registry";
import { createInstance } from "i18next";
import type { i18n } from "i18next";
import { parse } from "smol-toml";
import { z } from "zod";

import english from "./locales/en.toml?raw";
import korean from "./locales/ko.toml?raw";

interface Catalog {
  [key: string]: Catalog | string;
}

const catalog: z.ZodType<Catalog> = z.record(
  z.string().regex(/^[\w-]+$/),
  z.union([z.string().nonempty(), z.lazy(() => catalog)]),
);

function placeholders(message: string) {
  return new Set(
    Array.from(message.matchAll(/\{\{\s*-?\s*([^},]+)(?:,[^}]*)?\}\}/g), ([, name]) =>
      name?.trim(),
    ),
  );
}

function checkPlaceholders(
  source: string,
  message: string,
  context: z.RefinementCtx,
  path: string[],
) {
  const expected = placeholders(source);
  const actual = placeholders(message);
  if (actual.size !== expected.size || [...expected].some((name) => !actual.has(name))) {
    context.addIssue({
      code: "custom",
      path,
      message: `Expected the English placeholders: ${[...expected].join(", ") || "(none)"}`,
    });
  }
}

const messageText = z.string();
const isMessage = (value: Catalog | string): value is string =>
  messageText.safeParse(value).success;

function checkTranslation(
  source: Catalog,
  translated: Catalog,
  context: z.RefinementCtx,
  path: string[] = [],
) {
  for (const [key, message] of Object.entries(translated)) {
    const reference = Object.hasOwn(source, key) ? source[key] : undefined;
    const keyPath = [...path, key];
    if (reference === undefined) {
      context.addIssue({ code: "unrecognized_keys", keys: [key], path });
    } else if (isMessage(reference) && isMessage(message)) {
      checkPlaceholders(reference, message, context, keyPath);
    } else if (!isMessage(reference) && !isMessage(message)) {
      checkTranslation(reference, message, context, keyPath);
    } else {
      context.addIssue({
        code: "custom",
        path: keyPath,
        message: isMessage(reference) ? "Expected a message" : "Expected a table",
      });
    }
  }
}

const createI18n = async (
  language: string,
  catalogs = { en: english, ko: korean },
): Promise<i18n> => {
  const instance = createInstance(),
    fallback = catalog.parse(parse(catalogs.en)),
    localized = catalog.superRefine((translated, context) =>
      checkTranslation(fallback, translated, context),
    );
  await instance.init({
    fallbackLng: "en",
    interpolation: { escapeValue: false },
    lng: language,
    resources: {
      en: { translation: fallback },
      ko: { translation: localized.parse(parse(catalogs.ko)) },
    },
  });
  for (const encounter of registry) {
    if (encounter.settings !== undefined) {
      for (const locale of ["en", "ko"] as const) {
        instance.addResourceBundle(
          locale,
          `content:${encounter.id}`,
          encounter.catalogs[locale].settings,
        );
      }
    }
  }
  return instance;
};

export { createI18n };
