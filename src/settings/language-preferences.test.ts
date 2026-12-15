import { describe, expect, it, vi } from "vite-plus/test";

import { languagePreferences } from "./language-preferences";

vi.setConfig({ testTimeout: 5000 });

describe("browser language preference", () => {
  it.each([
    { locales: ["ko-KR", "en-US"], expected: "ko" },
    { locales: ["EN-us", "ko"], expected: "en" },
    { locales: ["fr-FR", "ko-KR"], expected: "ko" },
    { locales: ["ja-JP"], expected: "en" },
    { locales: [], expected: "en" },
  ])("picks $expected from $locales", ({ locales, expected }) => {
    expect(languagePreferences.fromBrowser(locales)).toBe(expected);
  });
});
