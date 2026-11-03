import { describe, expect, it, vi } from "vite-plus/test";

import { settings } from "./settings";

vi.setConfig({ testTimeout: 5000 });

// Keep migration coverage together so older saved versions remain visible.
describe("settings format", () => {
  it("round-trips independently selected languages", () => {
    const value = {
      contentLanguage: "en",
      logLanguage: "ja",
      overlayAlerts: true,
      overlayScale: 125,
      overlayStyle: "dark",
      overlayTimeline: true,
      soundEnabled: true,
      speechEnabled: false,
      timelineDensity: "compact",
      triggerOptions: { "summerford.testTriggerOutput": "Hello" },
      uiLanguage: "ko",
      version: 9,
    };
    expect(settings.decode(settings.encode(value))).toStrictEqual({ kind: "loaded", value });
    expect(() => settings.encode({ ...value, overlayScale: 0 })).toThrow(
      "Invalid option: expected one of 75|100|125|150",
    );
  });

  it("provides defaults only when the file is absent", () => {
    expect(settings.decode(undefined)).toStrictEqual({
      kind: "missing",
      value: {
        contentLanguage: "en",
        logLanguage: "unknown",
        overlayAlerts: true,
        overlayScale: 100,
        overlayStyle: "light",
        overlayTimeline: true,
        soundEnabled: true,
        speechEnabled: true,
        timelineDensity: "comfortable",
        triggerOptions: {},
        uiLanguage: "en",
        version: 9,
      },
    });
  });

  it("reads older version-one settings without a speech preference", () => {
    expect(
      settings.decode(
        'version = 1\nuiLanguage = "ko"\ncontentLanguage = "en"\nlogLanguage = "unknown"',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: { soundEnabled: true, speechEnabled: true, uiLanguage: "ko", version: 9 },
    });
  });

  it("round-trips a signed overlay position and migrates version two", () => {
    const value = {
      contentLanguage: "en",
      logLanguage: "unknown",
      overlayAlerts: true,
      overlayPosition: { left: -1200, top: 45 },
      overlayScale: 100,
      overlayStyle: "light",
      overlayTimeline: true,
      soundEnabled: true,
      speechEnabled: true,
      timelineDensity: "comfortable",
      triggerOptions: {},
      uiLanguage: "ko",
      version: 9,
    };
    expect(settings.decode(settings.encode(value))).toEqual({ kind: "loaded", value });
    expect(
      settings.decode(
        'version = 2\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = false',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: { soundEnabled: true, speechEnabled: false, version: 9 },
    });
  });

  it("migrates version three without losing the saved overlay position", () => {
    expect(
      settings.decode(
        'version = 3\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = false\n[overlayPosition]\nleft = -1200\ntop = 45',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: {
        overlayPosition: { left: -1200, top: 45 },
        soundEnabled: true,
        speechEnabled: false,
        version: 9,
      },
    });
  });

  it("migrates version four with both overlay sections visible", () => {
    expect(
      settings.decode(
        'version = 4\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = false\nsoundEnabled = false',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: { overlayAlerts: true, overlayTimeline: true, soundEnabled: false, version: 9 },
    });
  });

  it("migrates version five without overwriting the existing preferences", () => {
    expect(
      settings.decode(
        'version = 5\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = false\nsoundEnabled = true\noverlayAlerts = false\noverlayTimeline = true',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: { overlayAlerts: false, triggerOptions: {}, version: 9 },
    });
  });

  it("migrates version six with the previous default scale", () => {
    expect(
      settings.decode(
        'version = 6\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = false\nsoundEnabled = true\noverlayAlerts = false\noverlayTimeline = true\n[triggerOptions]\n"summerford.testTriggerOutput" = "Hello"',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: {
        overlayAlerts: false,
        overlayScale: 100,
        triggerOptions: { "summerford.testTriggerOutput": "Hello" },
        version: 9,
      },
    });
  });

  it("migrates version seven without changing overlay size", () => {
    expect(
      settings.decode(
        'version = 7\nuiLanguage = "en"\ncontentLanguage = "en"\nlogLanguage = "unknown"\nspeechEnabled = true\nsoundEnabled = true\noverlayAlerts = true\noverlayTimeline = true\noverlayScale = 125\n[triggerOptions]',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: { overlayScale: 125, timelineDensity: "comfortable", version: 9 },
    });
  });

  it("migrates version eight to the original light overlay", () => {
    const raw =
      'version = 8\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = true\nsoundEnabled = true\noverlayAlerts = false\noverlayTimeline = true\noverlayScale = 125\ntimelineDensity = "compact"\n[triggerOptions]';
    expect(settings.decode(raw)).toMatchObject({
      kind: "loaded",
      value: {
        overlayAlerts: false,
        overlayScale: 125,
        overlayStyle: "light",
        timelineDensity: "compact",
        version: 9,
      },
    });
  });

  it("preserves malformed or unsupported settings for recovery", () => {
    const malformed = "[broken",
      unsupported = "version = 99\nuiLanguage = 'ko'";
    expect(settings.decode(malformed)).toStrictEqual({ kind: "invalid", raw: malformed });
    expect(settings.decode(unsupported)).toStrictEqual({
      kind: "unsupported",
      raw: unsupported,
      version: 99,
    });
    expect(settings.decode("version = 1")).toStrictEqual({ kind: "invalid", raw: "version = 1" });
    expect(() => settings.encode({ version: 1 })).toThrow(
      /Invalid option: expected one of.*en.*ko/,
    );
  });
});
