import { createInstance } from "i18next";
import { parse } from "smol-toml";
import { z } from "zod";

import english from "./locales/en.toml?raw";
import korean from "./locales/ko.toml?raw";

const createI18n = async (language: string, catalogs = { en: english, ko: korean }) => {
  const instance = createInstance(),
    appMessages = z.strictObject({
      hostCounts: z.string().nonempty(),
      hostShapes: z.string().nonempty(),
      hostWaiting: z.string().nonempty(),
      instructionFailed: z.string().nonempty(),
      liveDescription: z.string().nonempty(),
      liveFailed: z.string().nonempty(),
      liveReady: z.string().nonempty(),
      liveTestDescription: z.string().nonempty(),
      liveTitle: z.string().nonempty(),
      liveWaiting: z.string().nonempty(),
      liveZoneWaiting: z.string().nonempty(),
      missingTranslation: z.string().nonempty(),
      north: z.string().nonempty(),
      overlayFailed: z.string().nonempty(),
      preview: z.string().nonempty(),
      previewContentLanguage: z.string().nonempty(),
      previewDescription: z.string().nonempty(),
      previewFinished: z.string().nonempty(),
      previewLanguageDescription: z.string().nonempty(),
      previewUiLanguage: z.string().nonempty(),
      previewWaiting: z.string().nonempty(),
      remaining: z.string().nonempty(),
      restartPreview: z.string().nonempty(),
      status: z.string().nonempty(),
      timelinePreview: z.string().nonempty(),
    }),
    catalogSchema = z.strictObject({ app: appMessages }),
    partialCatalogSchema = z.strictObject({ app: appMessages.partial().optional() });
  await instance.init({
    fallbackLng: "en",
    interpolation: { escapeValue: false },
    lng: language,
    resources: {
      en: { translation: catalogSchema.parse(parse(catalogs.en)) },
      ko: { translation: partialCatalogSchema.parse(parse(catalogs.ko)) },
    },
  });
  return instance;
};

export default createI18n;
