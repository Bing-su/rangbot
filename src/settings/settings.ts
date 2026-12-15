import { presentation } from "$src/lib/overlay/overlay-presentation";
import { overlayScale } from "$src/lib/overlay/overlay-scale";
import { surfaceOpacity } from "$src/lib/overlay/surface-opacity";
import { surfaceSize } from "$src/lib/overlay/surface-size";
import { timelineOptions } from "$src/lib/overlay/timeline-options";
import { parse, stringify } from "smol-toml";
import { z } from "zod";

import { alertOutput } from "./alert-output";
import { languagePreferences } from "./language-preferences";
import { triggerOptions } from "./trigger-options";

const version = 12,
  settingsSchema = z.strictObject({
    contentLanguage: languagePreferences.contentLanguage,
    logLanguage: languagePreferences.logLanguage,
    uiLanguage: languagePreferences.interfaceLanguage,
    overlayPosition: z.strictObject({ left: z.int32(), top: z.int32() }).optional(),
    alertsPosition: z.strictObject({ left: z.int32(), top: z.int32() }).optional(),
    speechEnabled: z.boolean(),
    soundEnabled: z.boolean(),
    alertOutput: alertOutput.schema.default(alertOutput.defaultMode),
    overlayAlerts: z.boolean(),
    overlayTimeline: z.boolean(),
    triggerOptions,
    overlayScale: overlayScale.schema,
    timelineDensity: presentation.timelineDensity,
    timelineOptions: timelineOptions.schema.default(timelineOptions.defaults),
    overlayStyle: presentation.style,
    surfaceSizes: z
      .strictObject({ timeline: surfaceSize.schema, alerts: surfaceSize.schema })
      .default(surfaceSize.defaults),
    surfaceOpacity: z
      .strictObject({ timeline: surfaceOpacity.schema, alerts: surfaceOpacity.schema })
      .default(surfaceOpacity.defaults),
    version: z.literal(version),
  }),
  defaults = {
    alertOutput: alertOutput.defaultMode,
    alertsPosition: undefined,
    contentLanguage: "followUi",
    logLanguage: "followPlugin",
    overlayAlerts: true,
    overlayScale: overlayScale.defaultValue,
    overlayStyle: "light",
    overlayTimeline: true,
    timelineDensity: "comfortable",
    timelineOptions: timelineOptions.defaults,
    surfaceSizes: surfaceSize.defaults,
    surfaceOpacity: surfaceOpacity.defaults,
    soundEnabled: true,
    speechEnabled: true,
    triggerOptions: {},
    uiLanguage: "system",
    version,
  } as const,
  read = (raw: string) => {
    const parsed = parse(raw),
      header = z.object({ version: z.number().int().nonnegative() }).safeParse(parsed);
    if (header.success && header.data.version !== version) {
      return { kind: "unsupported" as const, raw, version: header.data.version };
    }
    // The previous v12 default would otherwise lock the whole profile against writes.
    if (parsed.logLanguage === "unknown") {
      parsed.logLanguage = defaults.logLanguage;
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
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Persistence validates the candidate before writing a supported settings version.
  encode = (input: unknown) => stringify(settingsSchema.parse(input)),
  settings = { decode, defaults, encode, version } as const;

export { settings };
export type Settings = z.infer<typeof settingsSchema>;
