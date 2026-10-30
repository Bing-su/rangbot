import { parse, stringify } from "smol-toml";
import { z } from "zod";

const version = 1,
  settingsSchema = z.strictObject({
    contentLanguage: z.enum(["en", "ko"]),
    logLanguage: z.string().nonempty(),
    uiLanguage: z.enum(["en", "ko"]),
    version: z.literal(version),
  }),
  defaults = { contentLanguage: "en", logLanguage: "unknown", uiLanguage: "en", version } as const,
  read = (raw: string) => {
    const parsed = parse(raw),
      header = z.object({ version: z.number().int().nonnegative() }).safeParse(parsed),
      data = settingsSchema.safeParse(parsed);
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
