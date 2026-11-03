import { presentation } from "$src/lib/overlay/overlay-presentation";
import { overlayScale } from "$src/lib/overlay/overlay-scale";
import { parse, stringify } from "smol-toml";
import { z } from "zod";

import { triggerOptions } from "./trigger-options";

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
  legacySchemas = new Map<
    number,
    | typeof legacySchema
    | typeof previousSchema
    | typeof positionSchema
    | typeof audioSchema
    | typeof overlaySchema
    | typeof optionsSchema
    | typeof sizeSchema
    | typeof densitySchema
  >([
    [legacyVersion, legacySchema],
    [previousVersion, previousSchema],
    [positionVersion, positionSchema],
    [audioVersion, audioSchema],
    [overlayVersion, overlaySchema],
    [optionsVersion, optionsSchema],
    [sizeVersion, sizeSchema],
    [densityVersion, densitySchema],
  ] as const),
  // Validate the original version before supplying defaults for fields added later.
  migrate = (raw: string, parsed: unknown, sourceVersion: number) => {
    const schema = legacySchemas.get(sourceVersion);
    if (schema === undefined) {
      return { kind: "unsupported" as const, raw, version: sourceVersion };
    }
    const previous = schema.safeParse(parsed);
    if (!previous.success) {
      return { kind: "invalid" as const, raw };
    }
    const value = {
      ...overlayDefaults,
      soundEnabled: true,
      speechEnabled: true,
      triggerOptions: {},
      ...(sourceVersion <= previousVersion ? { overlayPosition: undefined } : {}),
      ...previous.data,
      version,
    };
    return { kind: "loaded" as const, value };
  },
  read = (raw: string) => {
    const parsed = parse(raw),
      header = z.object({ version: z.number().int().nonnegative() }).safeParse(parsed);
    if (header.success && header.data.version !== version) {
      return migrate(raw, parsed, header.data.version);
    }
    const data = settingsSchema.safeParse(parsed);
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

export { settings };
