import { createInstance } from "i18next";
import { parse } from "smol-toml";
import { z } from "zod";

const messages = z.record(z.string().nonempty(), z.string().nonempty()),
  catalog = z.strictObject({ messages }),
  createContentI18n = async (language: string, catalogs: { en: string; ko: string }) => {
    const instance = createInstance(),
      english = catalog.parse(parse(catalogs.en)),
      korean = catalog.parse(parse(catalogs.ko));
    await instance.init({
      fallbackLng: "en",
      interpolation: { escapeValue: false },
      keySeparator: false,
      lng: language,
      nsSeparator: false,
      resources: { en: { translation: english.messages }, ko: { translation: korean.messages } },
    });
    return instance;
  },
  translateContent = (
    instance: Awaited<ReturnType<typeof createContentI18n>>,
    key: string,
    options: { language?: string; values?: Record<string, number | string> | undefined } = {},
  ) => {
    const language = options.language ?? instance.language,
      // Nested translations may mutate replacement values, so copy them first.
      values = { ...options.values };
    if (instance.exists(key, { lng: language })) {
      const result = instance.t(key, { lng: language, replace: values, returnDetails: true });
      return { kind: "translated" as const, language: result.usedLng, text: result.res };
    }
    return { key, kind: "missing" as const };
  },
  content = { createI18n: createContentI18n, translate: translateContent };

export default content;
