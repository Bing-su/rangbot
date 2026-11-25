import { type Settings, settings } from "./settings";

// The active i18next instances report strings; encode validates the supported language codes.
type SettingsCandidate = Omit<Settings, "contentLanguage" | "uiLanguage"> & {
  contentLanguage: string;
  uiLanguage: string;
};

const key = "rangbot.settings",
  load = (getStorage: () => Pick<Storage, "getItem">) => {
    try {
      return settings.decode(getStorage().getItem(key) ?? undefined);
    } catch {
      return { kind: "error" as const };
    }
  },
  save = (getStorage: () => Pick<Storage, "setItem">, value: SettingsCandidate) => {
    try {
      const encoded = settings.encode(value);
      getStorage().setItem(key, encoded);
      return true;
    } catch {
      return false;
    }
  },
  settingsStore = { load, save };

export { settingsStore };
