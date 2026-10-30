import { describe, expect, it } from "vite-plus/test";

import createI18n from "./i18n";

describe("TOML translations", () => {
  it("uses the selected language and falls back to English", async () => {
    const i18n = await createI18n("ko");
    expect(i18n.t("app.status")).toBe("개발 환경 준비 중");
    await i18n.changeLanguage("fr");
    expect(i18n.t("app.status")).toBe("Development scaffold");
  });

  it("keeps language choices independent across instances", async () => {
    const english = await createI18n("en"),
      korean = await createI18n("ko");
    await english.changeLanguage("ko");
    expect(korean.t("app.status")).toBe("개발 환경 준비 중");
    await korean.changeLanguage("en");
    expect(english.t("app.status")).toBe("개발 환경 준비 중");
  });

  it("falls back for a missing translation and rejects an invalid fallback catalog", async () => {
    const catalogs = {
        en: '[app]\nstatus = "Ready"\nhostCounts = "Counts"\nhostShapes = "Shapes"\nhostWaiting = "Waiting"\ninstructionFailed = "Instruction failed"\nliveDescription = "Partial"\nliveTestDescription = "Test"\nliveFailed = "Failed"\nliveReady = "Ready"\nliveTitle = "Live"\nliveWaiting = "Waiting"\nliveZoneWaiting = "Waiting"\nnorth = "N"\noverlayFailed = "Overlay failed"\npreview = "Preview"\npreviewDescription = "Example"\npreviewFinished = "Finished"\npreviewLanguageDescription = "Preview only"\npreviewUiLanguage = "UI language"\npreviewContentLanguage = "Content language"\npreviewWaiting = "Waiting"\nrestartPreview = "Restart"\nremaining = "{{seconds}}s"\ntimelinePreview = "Timeline"\nmissingTranslation = "Missing {{key}}"',
        ko: "[app]",
      },
      i18n = await createI18n("ko", catalogs);
    expect(i18n.t("app.status")).toBe("Ready");
    await expect(createI18n("ko", { ...catalogs, en: "[app]" })).rejects.toThrow();
    await expect(createI18n("ko", { ...catalogs, ko: '[app]\nstatus = ""' })).rejects.toThrow();
  });
});
