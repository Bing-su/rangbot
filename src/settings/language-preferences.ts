import { z } from "zod";

const displayLanguage = z.enum(["ko", "en"]);
const interfaceLanguage = z.enum(["system", ...displayLanguage.options]);
const contentLanguage = z.enum(["followUi", ...displayLanguage.options]);

const fromBrowser = (locales: readonly string[]) => {
  for (const locale of locales) {
    const primary = locale.split("-")[0]?.toLowerCase();
    const supported = displayLanguage.safeParse(primary);
    if (supported.success) {
      return supported.data;
    }
  }
  return "en";
};

const pluginLanguage = z.enum(["en", "fr", "de", "ja", "cn", "ko", "tc"]);
const logLanguage = z.enum(["followPlugin", ...displayLanguage.options]);

const resolveLogLanguage = (
  selection: z.infer<typeof logLanguage>,
  detected: z.infer<typeof pluginLanguage> | undefined,
) => (selection === "followPlugin" ? (detected ?? "unknown") : selection);

const languagePreferences = {
  displayLanguage,
  interfaceLanguage,
  contentLanguage,
  fromBrowser,
  pluginLanguage,
  logLanguage,
  resolveLogLanguage,
};

export type PluginLanguage = z.infer<typeof pluginLanguage>;
export { languagePreferences };
