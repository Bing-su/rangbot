import { contentSettingsSchema } from "$src/settings/content-options";
import { settings } from "$src/settings/settings";
import { afterEach, describe, expect, it, vi } from "vite-plus/test";

import { settingsController } from "./settings-controller.svelte";

type Options = Parameters<typeof settingsController.create>[0];

vi.setConfig({ testTimeout: 5000 });

const setup = (raw?: string) => {
  const stored = new Map<string, string>();
  if (raw !== undefined) {
    stored.set("rangbot.settings", raw);
  }
  vi.stubGlobal("localStorage", {
    getItem: (key: string) => stored.get(key) ?? null,
    setItem: (key: string, value: string) => stored.set(key, value),
  });
  const diagnostic = vi.fn<Options["diagnostic"]>();
  const setContext = vi.fn<Options["setContext"]>();
  const controller = settingsController.create({
    diagnostic,
    hasHost: () => false,
    hasInput: () => false,
    setContext,
  });
  controller.load();
  return { controller, stored, diagnostic, setContext };
};

describe("settings controller persistence", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("applies the output mode without overwriting either overlay switch", () => {
    const { controller } = setup();
    controller.state.overlayTimeline = false;
    controller.state.overlayAlerts = true;
    controller.state.alertOutput = "sound";
    expect(controller.visibility).toEqual({ overlayTimeline: false, overlayAlerts: false });
    expect(controller.audioEnabled).toBe(true);
    controller.state.alertOutput = "text";
    expect(controller.visibility).toEqual({ overlayTimeline: false, overlayAlerts: true });
    expect(controller.audioEnabled).toBe(false);
    controller.state.overlayAlerts = false;
    expect(controller.visibility.overlayAlerts).toBe(false);
  });

  it("keeps opacity changes on the selected window across reloads", () => {
    const { controller, stored } = setup();
    controller.setOpacity("background", 17);
    controller.selectSurface("alerts");
    controller.setOpacity("content", 42);
    const restored = setup(stored.get("rangbot.settings")).controller;
    expect(restored.appearance.surfaceOpacity).toEqual({
      timeline: { background: 17, content: 100 },
      alerts: { background: 80, content: 42 },
    });
  });

  it("persists language modes without replacing them with resolved languages", () => {
    const { controller, stored } = setup();
    expect(controller.saveSettings()).toBe(true);
    expect(settings.decode(stored.get("rangbot.settings"))).toMatchObject({
      kind: "loaded",
      value: { uiLanguage: "system", contentLanguage: "followUi" },
    });
  });

  it("saves an offline content choice before committing or propagating context", () => {
    const { controller, stored, setContext } = setup();
    const option = contentSettingsSchema.parse({
      titleKey: "title",
      options: [{ id: "enabled", kind: "boolean", labelKey: "enabled", defaultValue: true }],
    }).options[0];
    if (option === undefined) {
      throw new Error("Missing option fixture");
    }
    controller.state.triggerOptions = { "other.keep": "preserved" };
    expect(controller.selectContentOption("example", option, "false")).toBe(true);
    expect(controller.state.triggerOptions).toEqual({
      "other.keep": "preserved",
      "example.enabled": "false",
    });
    expect(setContext).toHaveBeenCalledExactlyOnceWith({
      logLanguage: "unknown",
      options: controller.state.triggerOptions,
    });
    expect(settings.decode(stored.get("rangbot.settings"))).toMatchObject({
      kind: "loaded",
      value: { triggerOptions: controller.state.triggerOptions },
    });
    const previous = stored.get("rangbot.settings");
    setContext.mockClear();
    vi.stubGlobal("localStorage", {
      setItem: () => {
        throw new Error("Storage unavailable");
      },
    });
    expect(controller.selectContentOption("example", option, "true")).toBe(false);
    expect(controller.state.triggerOptions["example.enabled"]).toBe("false");
    expect(stored.get("rangbot.settings")).toBe(previous);
    expect(setContext).not.toHaveBeenCalled();
  });

  it("preserves unsupported data when a preference changes", () => {
    const raw = 'version = 999\nprivate = "keep"';
    const { controller, stored, diagnostic } = setup(raw);
    controller.state.soundEnabled = false;
    expect(controller.saveSettings()).toBe(false);
    expect(stored.get("rangbot.settings")).toBe(raw);
    expect(diagnostic).toHaveBeenCalledExactlyOnceWith("settingsError");
  });

  it("retains saved repairs and reports context application failures until the remaining choices are valid", () => {
    const { controller, stored, setContext } = setup();
    const option = contentSettingsSchema.parse({
      titleKey: "title",
      options: [{ id: "enabled", kind: "boolean", labelKey: "enabled", defaultValue: false }],
    }).options[0];
    if (option === undefined) {
      throw new Error("Missing option fixture");
    }
    controller.state.triggerOptions = { "other.invalid": "preserved" };
    setContext.mockImplementationOnce(() => {
      throw new Error("Another active option is invalid");
    });
    expect(controller.selectContentOption("example", option, "true")).toBe(false);
    expect(controller.state.settingsApplyFailed).toBe(true);
    expect(settings.decode(stored.get("rangbot.settings"))).toMatchObject({
      kind: "loaded",
      value: { triggerOptions: { "other.invalid": "preserved", "example.enabled": "true" } },
    });
    expect(controller.selectContentOption("example", option, "false")).toBe(true);
    expect(controller.state.settingsApplyFailed).toBe(false);
  });

  it("saves committed geometry while dragging, then commits only when positioning ends", () => {
    const { controller, stored } = setup();
    const original = controller.state.surfaceSizes.timeline.width;
    controller.receivePosition("timeline", { enabled: true, size: { width: 700, height: 600 } });
    controller.saveSettings();
    expect(settings.decode(stored.get("rangbot.settings"))).toMatchObject({
      kind: "loaded",
      value: { surfaceSizes: { timeline: { width: original } } },
    });
    controller.receivePosition("timeline", { enabled: false, position: { left: 120, top: 80 } });
    expect(settings.decode(stored.get("rangbot.settings"))).toMatchObject({
      kind: "loaded",
      value: {
        surfaceSizes: { timeline: { width: 700 } },
        overlayPosition: { left: 120, top: 80 },
      },
    });
  });

  it("retains the active preference and prior stored data when writing fails", () => {
    const { controller, stored } = setup();
    controller.saveSettings();
    const previous = stored.get("rangbot.settings");
    vi.stubGlobal("localStorage", {
      setItem: () => {
        throw new Error("Storage unavailable");
      },
    });
    controller.state.soundEnabled = false;
    expect(controller.saveSettings()).toBe(false);
    expect(controller.state.soundEnabled).toBe(false);
    expect(controller.state.settingsFailed).toBe(true);
    expect(stored.get("rangbot.settings")).toBe(previous);
  });
});
