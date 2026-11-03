import { settings } from "./settings";

const key = "rangbot.settings",
  load = (getStorage: () => Pick<Storage, "getItem">) => {
    try {
      return settings.decode(getStorage().getItem(key) ?? undefined);
    } catch {
      return { kind: "error" as const };
    }
  },
  save = (getStorage: () => Pick<Storage, "setItem">, value: unknown) => {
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
