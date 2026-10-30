import { describe, expect, it } from "vite-plus/test";

import settings from "./settings";

describe("settings format", () => {
  it("round-trips independently selected languages", () => {
    const value = { contentLanguage: "en", logLanguage: "ja", uiLanguage: "ko", version: 1 };
    expect(settings.decode(settings.encode(value))).toStrictEqual({ kind: "loaded", value });
  });

  it("provides defaults only when the file is absent", () => {
    expect(settings.decode(undefined)).toStrictEqual({
      kind: "missing",
      value: { contentLanguage: "en", logLanguage: "unknown", uiLanguage: "en", version: 1 },
    });
  });

  it("preserves malformed or unsupported settings for recovery", () => {
    const malformed = "[broken",
      unsupported = "version = 2\nuiLanguage = 'ko'";
    expect(settings.decode(malformed)).toStrictEqual({ kind: "invalid", raw: malformed });
    expect(settings.decode(unsupported)).toStrictEqual({
      kind: "unsupported",
      raw: unsupported,
      version: 2,
    });
    expect(settings.decode("version = 1")).toStrictEqual({ kind: "invalid", raw: "version = 1" });
    expect(() => settings.encode({ version: 1 })).toThrow();
  });
});
