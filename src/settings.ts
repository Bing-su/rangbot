import { parse, stringify } from "smol-toml";
import { z } from "zod";

import presentation from "./lib/overlay-presentation";
import overlayScale from "./overlay-scale";
import triggerOptions from "./trigger-options";

const legacyVersion = 1,
  maximumLogLanguageLength = 32,
  previousVersion = 2,
  positionVersion = 3,
  audioVersion = 4,
  overlayVersion = 5,
  optionsVersion = 6,
  sizeVersion = 7,
  densityVersion = 8,
  version = 9,
  languageFields = {
    contentLanguage: z.enum(["en", "ko"]),
    logLanguage: z.string().nonempty().max(maximumLogLanguageLength),
    uiLanguage: z.enum(["en", "ko"]),
  },
  legacySchema = z.strictObject({ ...languageFields, version: z.literal(legacyVersion) }),
  previousSchema = z.strictObject({
    ...languageFields,
    speechEnabled: z.boolean(),
    version: z.literal(previousVersion),
  }),
  positionSchema = z.strictObject({
    ...languageFields,
    overlayPosition: z.strictObject({ left: z.int32(), top: z.int32() }).optional(),
    speechEnabled: z.boolean(),
    version: z.literal(positionVersion),
  }),
  audioSchema = z.strictObject({
    ...positionSchema.shape,
    soundEnabled: z.boolean(),
    version: z.literal(audioVersion),
  }),
  overlaySchema = z.strictObject({
    ...audioSchema.shape,
    overlayAlerts: z.boolean(),
    overlayTimeline: z.boolean(),
    version: z.literal(overlayVersion),
  }),
  optionsSchema = z.strictObject({
    ...overlaySchema.shape,
    triggerOptions,
    version: z.literal(optionsVersion),
  }),
  sizeSchema = z.strictObject({
    ...optionsSchema.shape,
    overlayScale: overlayScale.schema,
    version: z.literal(sizeVersion),
  }),
  densitySchema = z.strictObject({
    ...sizeSchema.shape,
    timelineDensity: z.enum(["comfortable", "compact"]),
    version: z.literal(densityVersion),
  }),
  settingsSchema = z.strictObject({
    ...densitySchema.shape,
    overlayStyle: presentation.style,
    version: z.literal(version),
  }),
  overlayDefaults = {
    overlayAlerts: true,
    overlayScale: overlayScale.defaultValue,
    overlayStyle: "light" as const,
    overlayTimeline: true,
    timelineDensity: "comfortable" as const,
  },
  defaults = {
    contentLanguage: "en",
    logLanguage: "unknown",
    ...overlayDefaults,
    soundEnabled: true,
    speechEnabled: true,
    triggerOptions: {},
    uiLanguage: "en",
    version,
  } as const,
  // Preserve unsupported or malformed versions while migrating known settings.
  // oxlint-disable-next-line max-statements
  read = (raw: string) => {
    const parsed = parse(raw),
      header = z.object({ version: z.number().int().nonnegative() }).safeParse(parsed),
      data = settingsSchema.safeParse(parsed);
    if (header.success && header.data.version === legacyVersion) {
      const legacy = legacySchema.safeParse(parsed);
      if (legacy.success) {
        return {
          kind: "loaded" as const,
          value: {
            ...legacy.data,
            ...overlayDefaults,
            overlayPosition: undefined,
            soundEnabled: true,
            speechEnabled: true,
            triggerOptions: {},
            version,
          },
        };
      }
      return { kind: "invalid" as const, raw };
    }
    if (header.success && header.data.version === previousVersion) {
      const previous = previousSchema.safeParse(parsed);
      if (previous.success) {
        return {
          kind: "loaded" as const,
          value: {
            ...previous.data,
            ...overlayDefaults,
            overlayPosition: undefined,
            soundEnabled: true,
            triggerOptions: {},
            version,
          },
        };
      }
      return { kind: "invalid" as const, raw };
    }
    if (header.success && header.data.version === positionVersion) {
      const previous = positionSchema.safeParse(parsed);
      if (previous.success) {
        return {
          kind: "loaded" as const,
          value: {
            ...previous.data,
            ...overlayDefaults,
            soundEnabled: true,
            triggerOptions: {},
            version,
          },
        };
      }
      return { kind: "invalid" as const, raw };
    }
    if (header.success && header.data.version === audioVersion) {
      const previous = audioSchema.safeParse(parsed);
      if (previous.success) {
        return {
          kind: "loaded" as const,
          value: { ...previous.data, ...overlayDefaults, triggerOptions: {}, version },
        };
      }
      return { kind: "invalid" as const, raw };
    }
    if (header.success && header.data.version === overlayVersion) {
      const previous = overlaySchema.safeParse(parsed);
      if (previous.success) {
        return {
          kind: "loaded" as const,
          value: {
            ...previous.data,
            overlayScale: overlayScale.defaultValue,
            overlayStyle: "light" as const,
            timelineDensity: "comfortable" as const,
            triggerOptions: {},
            version,
          },
        };
      }
      return { kind: "invalid" as const, raw };
    }
    if (header.success && header.data.version === optionsVersion) {
      const previous = optionsSchema.safeParse(parsed);
      if (previous.success) {
        return {
          kind: "loaded" as const,
          value: {
            ...previous.data,
            overlayScale: overlayScale.defaultValue,
            overlayStyle: "light" as const,
            timelineDensity: "comfortable" as const,
            version,
          },
        };
      }
      return { kind: "invalid" as const, raw };
    }
    if (header.success && header.data.version === sizeVersion) {
      const previous = sizeSchema.safeParse(parsed);
      if (previous.success) {
        return {
          kind: "loaded" as const,
          value: {
            ...previous.data,
            overlayStyle: "light" as const,
            timelineDensity: "comfortable" as const,
            version,
          },
        };
      }
      return { kind: "invalid" as const, raw };
    }
    if (header.success && header.data.version === densityVersion) {
      const previous = densitySchema.safeParse(parsed);
      if (previous.success) {
        return {
          kind: "loaded" as const,
          value: { ...previous.data, overlayStyle: "light" as const, version },
        };
      }
      return { kind: "invalid" as const, raw };
    }
    if (header.success && header.data.version !== version) {
      return { kind: "unsupported" as const, raw, version: header.data.version };
    }
    if (data.success) {
      return { kind: "loaded" as const, value: data.data };
    }
    return { kind: "invalid" as const, raw };
  },
  decode = (raw: string | undefined) => {
    if (raw === undefined) {
      return { kind: "missing" as const, value: defaults };
    }
    try {
      return read(raw);
    } catch {
      return { kind: "invalid" as const, raw };
    }
  },
  encode = (input: unknown) => stringify(settingsSchema.parse(input)),
  settings = { decode, encode };

export default settings;
