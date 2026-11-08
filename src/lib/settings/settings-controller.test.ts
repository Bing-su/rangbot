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
  const controller = settingsController.create({
    diagnostic,
    languages: () => ({ uiLanguage: "ko", contentLanguage: "en" }),
    hasHost: () => false,
    hasInput: () => false,
    setContext: () => undefined,
  });
  controller.load();
  return { controller, stored, diagnostic };
};

describe("settings controller persistence", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("resolves unsaved languages from the current application language", () => {
    const { controller, stored } = setup();
    expect(controller.saveSettings()).toBe(true);
    expect(settings.decode(stored.get("rangbot.settings"))).toMatchObject({
      kind: "loaded",
      value: { uiLanguage: "ko", contentLanguage: "en" },
    });
  });

  it("preserves unsupported data when a preference changes", () => {
    const raw = 'version = 999\nprivate = "keep"';
    const { controller, stored, diagnostic } = setup(raw);
    controller.state.soundEnabled = false;
    expect(controller.saveSettings()).toBe(false);
    expect(stored.get("rangbot.settings")).toBe(raw);
    expect(diagnostic).toHaveBeenCalledExactlyOnceWith("settingsError");
  });

  it("saves committed geometry while dragging, then commits only when positioning ends", () => {
    const { controller, stored } = setup();
    const original = controller.state.surfaceSizes.timeline.width;
    controller.state.setupStep = "position";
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
    expect(controller.state.setupStep).toBe("audio");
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
