import settings from "./settings";

const key = "cactbot3.settings",
  load = (getStorage: () => Storage) => {
    try {
      return settings.decode(getStorage().getItem(key) ?? undefined);
    } catch {
      return { kind: "error" as const };
    }
  },
  save = (getStorage: () => Storage, value: unknown) => {
    try {
      const encoded = settings.encode(value);
      getStorage().setItem(key, encoded);
      return true;
    } catch {
      return false;
    }
  },
  settingsStore = { load, save };

export default settingsStore;
