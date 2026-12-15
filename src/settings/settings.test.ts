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
import { stringify } from "smol-toml";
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
    uiLanguage: constantFrom("en", "ko", "system"),
    contentLanguage: constantFrom("en", "ko", "followUi"),
    logLanguage: constantFrom("followPlugin", "en", "ko"),
    alertOutput: constantFrom("textAndSound", "sound", "text", "none"),
    overlayAlerts: boolean(),
    overlayTimeline: boolean(),
    soundEnabled: boolean(),
    speechEnabled: boolean(),
    overlayScale: constantFrom(75, 100, 125, 150),
    overlayStyle: constantFrom("light", "dark"),
    timelineDensity: constantFrom("comfortable", "compact"),
    timelineOptions: record({
      fps: constantFrom(30, 60),
      motion: constantFrom("none", "reduced", "brief", "smooth"),
      history: constantFrom(0, 1, 2),
      progressSeconds: constantFrom(10, 15, 20),
      structure: boolean(),
      decimals: constantFrom("always", "imminent"),
    }),
    surfaceSizes: record({ timeline: dimensions, alerts: dimensions }),
    surfaceOpacity: record({ timeline: opacity, alerts: opacity }),
    triggerOptions: dictionary(
      stringMatching(/^[A-Za-z0-9._-]{1,16}$/).filter((key) => key !== "__proto__"),
      // At most 80 UTF-16 units stays below the 256-unit option limit while exercising TOML escapes.
      string({ unit: constantFrom("a", "한", "😀", "\n", "\t", '"', "\\", "é"), maxLength: 40 }),
      { maxKeys: 4 },
    ),
  });

describe("settings format", () => {
  it("normalizes the previous default only on read and never saves it as a preference", () => {
    const previous = { ...settings.defaults, logLanguage: "unknown" };
    expect(settings.decode(stringify(previous))).toMatchObject({
      kind: "loaded",
      value: { logLanguage: "followPlugin" },
    });
    expect(() => settings.encode(previous)).toThrow("logLanguage");
  });
  it.each(["followPlugni", "ja"])("rejects unsupported log preference %s", (logLanguage) => {
    const raw = stringify({ ...settings.defaults, logLanguage });
    expect(settings.decode(raw).kind).toBe("invalid");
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

  it("preserves source text when an option key would be dropped", () => {
    const defaults = settings.decode(undefined);
    if (defaults.kind !== "missing") {
      throw new Error("Expected default settings");
    }
    const triggerOptions = Object.fromEntries([["__proto__", "keep this value"]]),
      value = { ...defaults.value, triggerOptions },
      source = value;
    const raw = stringify(source);
    expect(settings.decode(stringify({ ...source, triggerOptions: {} })).kind).toBe("loaded");
    expect(() => settings.encode(value)).toThrow("Unsupported option key");
    expect(settings.decode(raw)).toEqual({ kind: "invalid", raw });
    expect(Object.entries(triggerOptions)).toEqual([["__proto__", "keep this value"]]);
  });

  it.each([0, 1, 6, 11, 13, 99])(
    "preserves unsupported version %s without migration",
    (version) => {
      const raw = `version = ${version}\nprivate = "keep"`;
      expect(settings.decode(raw)).toEqual({ kind: "unsupported", raw, version });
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
        alertOutput: "textAndSound",
        surfaceSizes: surfaceSize.defaults,
        surfaceOpacity: surfaceOpacity.defaults,
        contentLanguage: "followUi",
        logLanguage: "followPlugin",
        overlayAlerts: true,
        overlayScale: 100,
        overlayStyle: "light",
        overlayTimeline: true,
        soundEnabled: true,
        speechEnabled: true,
        timelineDensity: "comfortable",
        timelineOptions: {
          fps: 60,
          motion: "smooth",
          history: 1,
          progressSeconds: 15,
          structure: true,
          decimals: "imminent",
        },
        triggerOptions: {},
        uiLanguage: "system",
        version: 12,
      },
    });
  });

  it("loads older version 12 settings with their channel preferences intact", () => {
    const { alertOutput: _mode, timelineOptions: _timelineOptions, ...legacy } = settings.defaults;
    const value = { ...legacy, soundEnabled: false, speechEnabled: false, overlayAlerts: false };
    expect(settings.decode(stringify(value))).toEqual({
      kind: "loaded",
      value: {
        ...value,
        alertOutput: "textAndSound",
        timelineOptions: {
          fps: 60,
          motion: "smooth",
          history: 1,
          progressSeconds: 15,
          structure: true,
          decimals: "imminent",
        },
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
    expect(settings.decode("version = 12")).toStrictEqual({ kind: "invalid", raw: "version = 12" });
    expect(() => settings.encode({ ...settings.defaults, version: 1 })).toThrow("version");
  });
});
