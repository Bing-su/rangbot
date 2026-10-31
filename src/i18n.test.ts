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
        en: '[app]\naudioOnly = "Audio only"\nrecentAlerts = "Recent alerts"\nrecentAlertsEmpty = "No alerts"\nstatus = "Ready"\nhostCounts = "Counts"\nhostShapes = "Shapes"\nhostWaiting = "Waiting"\ninstructionFailed = "Instruction failed"\nliveDescription = "Partial"\nliveTestDescription = "Test"\nliveFailed = "Failed"\nliveReady = "Ready"\noverlayAlertsLabel = "Alerts"\noverlayTimelineLabel = "Timeline"\noverlayScale = "Size"\noverlayScaleFailed = "Size failed"\noverlayVisibility = "Visibility"\nliveTimeline = "Live timeline"\nliveTitle = "Live"\nliveWaiting = "Waiting"\nliveZoneWaiting = "Waiting"\nlocalRole = "Role {{role}}"\nroledps = "Damage"\nrolehealer = "Healer"\nroletank = "Tank"\nroleunknown = "Unknown"\nlogLanguage = "Log language"\nlogLanguageCurrent = "Log {{language}}"\nlogLanguageHelp = "Log help"\nlogLanguageUnknown = "Unknown"\nnorth = "N"\noverlayFailed = "Overlay failed"\npreview = "Preview"\npreviewDescription = "Example"\npreviewFinished = "Finished"\npreviewLanguageDescription = "Preview only"\npreviewUiLanguage = "UI language"\npreviewContentLanguage = "Content language"\npreviewWaiting = "Waiting"\nrestartPreview = "Restart"\nremaining = "{{seconds}}s"\ntestConfigLabel = "Test output"\ntimelineActive = "Active {{label}}"\ntimelineComfortable = "Comfortable"\ntimelineCompact = "Compact"\ntimelineDensity = "Timeline density"\ntimelinePreview = "Timeline"\nmissingTranslation = "Missing {{key}}"\nmoreAlerts = "More {{additional}}"\nseverityalarm = "Alarm"\nseverityalert = "Alert"\nseverityinfo = "Info"\nsettingsFailed = "Settings failed"\nsoundDisabled = "Enable sound"\nsoundEnabled = "Mute sound"\nsoundFailed = "Sound failed"\nspeechDisabled = "Enable"\nspeechEnabled = "Mute"\nspeechFailed = "Failed"',
        ko: "[app]",
      },
      i18n = await createI18n("ko", {
        ...catalogs,
        en: `${catalogs.en}\noverlayStyle = "Style"\noverlayStylelight = "Light"\noverlayStyledark = "Dark"\noverlayPreview = "Preview"\noverlayPreviewFailed = "Preview failed"\npositionDone = "Done"\npositionHelp = "Help"\npositionOverlay = "Move"\npositionRestoreFailed = "Position failed"\nliveWrongZone = "Wrong zone"\ndiagnosticsEmpty = "Empty"\ndiagnosticsTitle = "Diagnostics"\n[diagnostics]\nconnected = "Connected"\nconnecting = "Connecting"\nerror = "Error"\ninfo = "Info"\ninputError = "Input error"\ninputLost = "Input lost"\noverlayError = "Overlay error"\nproximityExpired = "Watch ended"\nproximityStarted = "Watch started"\nreconnecting = "Reconnecting"\nsettingsError = "Settings error"\nsoundError = "Sound error"\nspeechError = "Speech error"\ntimeout = "Timeout"\nwarning = "Warning"`,
      });
    expect(i18n.t("app.status")).toBe("Ready");
    await expect(createI18n("ko", { ...catalogs, en: "[app]" })).rejects.toThrow();
    await expect(createI18n("ko", { ...catalogs, ko: '[app]\nstatus = ""' })).rejects.toThrow();
  });
});
