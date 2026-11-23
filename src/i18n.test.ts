import { describe, expect, it, vi } from "vite-plus/test";

import { createI18n } from "./i18n";
import englishCatalog from "./locales/en.toml?raw";

vi.setConfig({ testTimeout: 5000 });

describe("TOML translations", () => {
  it("uses the selected language and falls back to English", async () => {
    const i18n = await createI18n("ko");
    expect(i18n.t("training.title")).toBe("훈련 재생");
    await i18n.changeLanguage("fr");
    expect(i18n.t("training.title")).toBe("Training replay");
  });

  it("keeps language choices independent across instances", async () => {
    const english = await createI18n("en"),
      korean = await createI18n("ko");
    await english.changeLanguage("ko");
    expect(korean.t("training.title")).toBe("훈련 재생");
    await korean.changeLanguage("en");
    expect(english.t("training.title")).toBe("훈련 재생");
  });

  it("falls back for a missing translation and rejects an invalid fallback catalog", async () => {
    const catalogs = { en: englishCatalog, ko: '[training.state]\nplaying = "재생 중"' },
      i18n = await createI18n("ko", catalogs);
    expect(i18n.t("training.state.playing")).toBe("재생 중");
    expect(i18n.t("training.state.paused")).toBe("Paused");
    await expect(
      createI18n("ko", { ...catalogs, en: "[overlay.position]\nwidth = 123" }),
    ).rejects.toThrow("Invalid input: expected string, received number");
    await expect(createI18n("ko", { ...catalogs, ko: '[training]\ntitle = ""' })).rejects.toThrow(
      "Too small: expected string to have >=1 characters",
    );
  });

  it("accepts a new nested UI message from the catalogs and checks its key and placeholders", async () => {
    const en = englishCatalog.replace(
        "[replay.inspection.change]\n",
        '[replay.inspection.change]\nscore = "Round {{round}} · {{score}}"\n',
      ),
      ko = '[replay.inspection.change]\nscore = "{{score}}점 · {{round}}회차"',
      i18n = await createI18n("ko", { en, ko });
    expect(i18n.t("replay.inspection.change.score", { round: 2, score: 5 })).toBe("5점 · 2회차");
    expect(i18n.t("replay.inspection.change.emitted")).toBe("Issued");
    await expect(
      createI18n("ko", { en, ko: ko.replace("score =", "scroe =") }),
    ).rejects.toMatchObject({
      issues: [
        { code: "unrecognized_keys", path: ["replay", "inspection", "change"], keys: ["scroe"] },
      ],
    });
    await expect(
      createI18n("ko", { en, ko: ko.replace(" · {{round}}회차", "") }),
    ).rejects.toMatchObject({
      issues: [
        {
          path: ["replay", "inspection", "change", "score"],
          message: "Expected the English placeholders: round, score",
        },
      ],
    });
    await expect(
      createI18n("ko", { en, ko: '[replay.inspection]\nchange = "변경"' }),
    ).rejects.toMatchObject({
      issues: [{ path: ["replay", "inspection", "change"], message: "Expected a table" }],
    });
  });
});
