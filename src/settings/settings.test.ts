import { surfaceOpacity } from "$src/lib/overlay/surface-opacity";
import { surfaceSize } from "$src/lib/overlay/surface-size";
import { parse, stringify } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";

import { settings } from "./settings";

vi.setConfig({ testTimeout: 5000 });

// Keep migration coverage together so older saved versions remain visible.
describe("settings format", () => {
  it("preserves version-eleven window geometry and adds recommended opacity defaults", () => {
    const defaults = settings.decode(undefined);
    if (defaults.kind !== "missing") {
      throw new Error("Expected default settings");
    }
    const old = parse(
      settings.encode({
        ...defaults.value,
        surfaceSizes: {
          timeline: { width: 620, height: 720 },
          alerts: { width: 710, height: 500 },
        },
      }),
    );
    old.version = 11;
    delete old.surfaceOpacity;
    expect(settings.decode(stringify(old))).toMatchObject({
      kind: "loaded",
      value: {
        version: 12,
        surfaceSizes: {
          timeline: { width: 620, height: 720 },
          alerts: { width: 710, height: 500 },
        },
        surfaceOpacity: surfaceOpacity.defaults,
      },
    });
  });

  it("round-trips independent opacity values and rejects values outside the percentage range", () => {
    const defaults = settings.decode(undefined);
    if (defaults.kind !== "missing") {
      throw new Error("Expected default settings");
    }
    const value = {
      ...defaults.value,
      surfaceOpacity: {
        timeline: { background: 0, content: 50 },
        alerts: { background: 100, content: 0 },
      },
    };
    expect(settings.decode(settings.encode(value))).toMatchObject({
      kind: "loaded",
      value: { surfaceOpacity: value.surfaceOpacity },
    });
    expect(() =>
      settings.encode({
        ...value,
        surfaceOpacity: { ...value.surfaceOpacity, timeline: { background: -1, content: 50 } },
      }),
    ).toThrow("Too small");
    expect(() =>
      settings.encode({
        ...value,
        surfaceOpacity: { ...value.surfaceOpacity, alerts: { background: 80, content: 101 } },
      }),
    ).toThrow("Too big");
  });
  it("round-trips independently selected languages", () => {
    const value = {
      alertsPosition: { left: 420, top: 80 },
      surfaceSizes: surfaceSize.defaults,
      surfaceOpacity: surfaceOpacity.defaults,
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
      version: 12,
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
        alertsPosition: undefined,
        surfaceSizes: surfaceSize.defaults,
        surfaceOpacity: surfaceOpacity.defaults,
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
        version: 12,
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
      value: { soundEnabled: true, speechEnabled: true, uiLanguage: "ko", version: 12 },
    });
  });

  it("round-trips a signed overlay position and migrates version two", () => {
    const value = {
      contentLanguage: "en",
      logLanguage: "unknown",
      overlayAlerts: true,
      overlayPosition: { left: -1200, top: 45 },
      surfaceSizes: surfaceSize.defaults,
      surfaceOpacity: surfaceOpacity.defaults,
      overlayScale: 100,
      overlayStyle: "light",
      overlayTimeline: true,
      soundEnabled: true,
      speechEnabled: true,
      timelineDensity: "comfortable",
      triggerOptions: {},
      uiLanguage: "ko",
      version: 12,
    };
    expect(settings.decode(settings.encode(value))).toEqual({ kind: "loaded", value });
    expect(
      settings.decode(
        'version = 2\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = false',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: { soundEnabled: true, speechEnabled: false, version: 12 },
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
        version: 12,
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
      value: { overlayAlerts: true, overlayTimeline: true, soundEnabled: false, version: 12 },
    });
  });

  it("migrates version five without overwriting the existing preferences", () => {
    expect(
      settings.decode(
        'version = 5\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = false\nsoundEnabled = true\noverlayAlerts = false\noverlayTimeline = true',
      ),
    ).toMatchObject({
      kind: "loaded",
      value: { overlayAlerts: false, triggerOptions: {}, version: 12 },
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
        version: 12,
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
      value: { overlayScale: 125, timelineDensity: "comfortable", version: 12 },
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
        version: 12,
      },
    });
  });

  it("migrates version nine without losing its theme, options or timeline position", () => {
    const decoded = settings.decode(undefined);
    if (decoded.kind !== "missing") {
      throw new Error("Expected default settings");
    }
    const raw = settings
      .encode({
        ...decoded.value,
        overlayStyle: "dark",
        overlayPosition: { left: -1200, top: 45 },
        triggerOptions: { "summerford.testTriggerOutput": "Hello" },
      })
      .replace("version = 12", "version = 9")
      .split("[surfaceSizes.timeline]")[0];
    expect(settings.decode(raw)).toMatchObject({
      kind: "loaded",
      value: {
        version: 12,
        overlayStyle: "dark",
        overlayPosition: { left: -1200, top: 45 },
        triggerOptions: { "summerford.testTriggerOutput": "Hello" },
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

  it("migrates version ten with the previous physical scale and preserves both positions", () => {
    const raw = `version = 10
uiLanguage = "ko"
contentLanguage = "en"
logLanguage = "ko"
speechEnabled = false
soundEnabled = true
overlayAlerts = true
overlayTimeline = false
overlayScale = 125
overlayStyle = "dark"
timelineDensity = "compact"
[triggerOptions]
[overlayPosition]
left = -1200
top = 45
[alertsPosition]
left = 500
top = 80`;
    expect(settings.decode(raw)).toMatchObject({
      kind: "loaded",
      value: {
        version: 12,
        overlayPosition: { left: -1200, top: 45 },
        alertsPosition: { left: 500, top: 80 },
        speechEnabled: false,
        overlayTimeline: false,
        surfaceSizes: {
          timeline: { width: 475, height: 550 },
          alerts: { width: 700, height: 550 },
        },
      },
    });
  });
});
