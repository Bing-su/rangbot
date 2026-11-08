import { surfaceOpacity } from "$src/lib/overlay/surface-opacity";
import { surfaceSize } from "$src/lib/overlay/surface-size";
import {
  assert,
  boolean,
  constant,
  constantFrom,
  dictionary,
  integer,
  property,
  record,
  string,
  stringMatching,
} from "fast-check";
import { parse, stringify } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";

import { settings } from "./settings";

vi.setConfig({ testTimeout: 5000 });

const position = record({
    left: integer({ min: -2_147_483_648, max: 2_147_483_647 }),
    top: integer({ min: -2_147_483_648, max: 2_147_483_647 }),
  }),
  positions = record({ overlayPosition: position, alertsPosition: position }, { requiredKeys: [] }),
  dimensions = record({
    width: integer({ min: 240, max: 900 }),
    height: integer({ min: 120, max: 1600 }),
  }),
  opacity = record({
    background: integer({ min: 0, max: 100 }),
    content: integer({ min: 0, max: 100 }),
  }),
  persistedSettings = record({
    version: constant(12),
    uiLanguage: constantFrom("en", "ko"),
    contentLanguage: constantFrom("en", "ko"),
    logLanguage: constantFrom("unknown", "en", "ko", "ja", "fr", "de"),
    overlayAlerts: boolean(),
    overlayTimeline: boolean(),
    soundEnabled: boolean(),
    speechEnabled: boolean(),
    overlayScale: constantFrom(75, 100, 125, 150),
    overlayStyle: constantFrom("light", "dark"),
    timelineDensity: constantFrom("comfortable", "compact"),
    surfaceSizes: record({ timeline: dimensions, alerts: dimensions }),
    surfaceOpacity: record({ timeline: opacity, alerts: opacity }),
    triggerOptions: dictionary(
      stringMatching(/^[A-Za-z0-9._-]{1,16}$/).filter((key) => key !== "__proto__"),
      // At most 80 UTF-16 units stays below the 256-unit option limit while exercising TOML escapes.
      string({ unit: constantFrom("a", "한", "😀", "\n", "\t", '"', "\\", "é"), maxLength: 40 }),
      { maxKeys: 4 },
    ),
  });

// Keep migration coverage together so older saved versions remain visible.
describe("settings format", () => {
  it("preserves version-eleven window geometry and adds recommended opacity defaults", () => {
    assert(
      property(persistedSettings, positions, (preferences, windows) => {
        const value = { ...preferences, ...windows },
          old = parse(settings.encode(value));
        old.version = 11;
        delete old.surfaceOpacity;
        // Persistence preserves values; an absent optional position may be returned as undefined.
        expect(settings.decode(stringify(old))).toEqual({
          kind: "loaded",
          value: { ...value, surfaceOpacity: surfaceOpacity.defaults },
        });
      }),
      { numRuns: 100 },
    );
  });

  it("rejects invalid opacity percentages and overlay scales", () => {
    const defaults = settings.decode(undefined);
    if (defaults.kind !== "missing") {
      throw new Error("Expected default settings");
    }
    const value = defaults.value;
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
    expect(() => settings.encode({ ...value, overlayScale: 0 })).toThrow(
      "Invalid option: expected one of 75|100|125|150",
    );
  });
  it("round-trips independent preferences, signed window positions and Unicode options without mutation", () => {
    assert(
      property(persistedSettings, positions, (preferences, windows) => {
        const value = { ...preferences, ...windows },
          original = structuredClone(value);
        // TOML does not preserve JavaScript prototypes, including generated null-prototype option maps.
        expect(settings.decode(settings.encode(value))).toEqual({ kind: "loaded", value });
        expect(value).toEqual(original);
      }),
      { numRuns: 100 },
    );
  });

  it.each([6, 11, 12])(
    "preserves version %s source text when an option key would be dropped",
    (version) => {
      const defaults = settings.decode(undefined);
      if (defaults.kind !== "missing") {
        throw new Error("Expected default settings");
      }
      const triggerOptions = Object.fromEntries([["__proto__", "keep this value"]]),
        value = { ...defaults.value, triggerOptions },
        source = parse(stringify({ ...value, version }));
      if (version < 12) {
        delete source.surfaceOpacity;
      }
      if (version === 6) {
        delete source.overlayScale;
        delete source.timelineDensity;
        delete source.overlayStyle;
        delete source.surfaceSizes;
      }
      const raw = stringify(source);
      expect(settings.decode(stringify({ ...source, triggerOptions: {} })).kind).toBe("loaded");
      expect(() => settings.encode(value)).toThrow("Unsupported option key");
      expect(settings.decode(raw)).toEqual({ kind: "invalid", raw });
      expect(Object.entries(triggerOptions)).toEqual([["__proto__", "keep this value"]]);
    },
  );

  it("preserves ordinary object-property names as option keys", () => {
    const defaults = settings.decode(undefined);
    if (defaults.kind !== "missing") {
      throw new Error("Expected default settings");
    }
    const value = {
      ...defaults.value,
      triggerOptions: {
        constructor: "constructor value",
        prototype: "prototype value",
        toString: "string value",
      },
    };
    expect(settings.decode(settings.encode(value))).toEqual({ kind: "loaded", value });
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

  it("migrates version two without overwriting its speech preference", () => {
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
