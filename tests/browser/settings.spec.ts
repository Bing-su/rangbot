import { expect, test } from "@playwright/test";

import { chooseSetting } from "./settings-controls";
import { installSurfaceHost, sendInput, surfaceFrame } from "./surface-host";

for (const viewport of [
  { width: 1257, height: 480 },
  { width: 320, height: 480 },
]) {
  test(`keeps navigation fixed while diagnostics scrolls at ${viewport.width}px`, async ({
    page,
  }) => {
    await page.setViewportSize(viewport);
    await page.goto("/");
    const navigation = page.getByRole("tablist", { name: "Plugin sections", exact: true }),
      diagnostics = navigation.getByRole("tab", { name: "Diagnostics", exact: true }),
      encounter = navigation.getByRole("tab", { name: "Encounter", exact: true });
    await expect(navigation).toBeVisible();
    await page.evaluate(async () => {
      await document.fonts.ready;
    });
    const originalBounds = await navigation.boundingBox(),
      originalDiagnosticsBounds = await diagnostics.boundingBox();
    await diagnostics.click();
    await expect(page.getByRole("tab", { name: "Full Test", exact: true })).toBeVisible();
    expect(await navigation.boundingBox()).toEqual(originalBounds);
    expect(await diagnostics.boundingBox()).toEqual(originalDiagnosticsBounds);
    await expect(encounter).toBeInViewport();
    const panel = page.getByRole("tabpanel", { name: "Diagnostics", exact: true });
    await panel.evaluate((element) => {
      element.scrollTop = element.scrollHeight;
    });
    expect(await panel.evaluate((element) => element.scrollTop)).toBeGreaterThan(0);
    expect(await navigation.boundingBox()).toEqual(originalBounds);
    await expect(encounter).toBeInViewport();
    expect(await page.evaluate(() => document.documentElement.scrollHeight)).toBe(viewport.height);
    await test.step("open the connection check from a scrolled page", async () => {
      await page.getByRole("button", { name: /Diagnostics · Waiting for ACT/ }).click();
      await expect.poll(async () => panel.evaluate((element) => element.scrollTop)).toBe(0);
      await expect(page.getByRole("tab", { name: "Full Test", exact: true })).toBeInViewport();
    });
    await encounter.click();
    expect(await navigation.boundingBox()).toEqual(originalBounds);
  });
}

test("gives navigation hover feedback and preserves keyboard focus", async ({ page }) => {
  await page.goto("/");
  const navigation = page.getByRole("tablist", { name: "Plugin sections", exact: true });
  const encounter = navigation.getByRole("tab", { name: "Encounter", exact: true });
  const settings = navigation.getByRole("tab", { name: "App settings", exact: true });
  const background = await encounter.evaluate(
    (element) => getComputedStyle(element).backgroundColor,
  );
  await encounter.hover();
  await expect(encounter).not.toHaveCSS("background-color", background);
  await expect(encounter).toHaveCSS("cursor", "pointer");
  const selectedBackground = await settings.evaluate(
    (element) => getComputedStyle(element).backgroundColor,
  );
  await settings.hover();
  await expect(settings).not.toHaveCSS("background-color", selectedBackground);
  await settings.focus();
  await page.keyboard.press("ArrowUp");
  await expect(encounter).toBeFocused();
  await expect(encounter).toHaveCSS("outline-style", "solid");
});

test("keeps saved preview bounds and leaves alert margins transparent", async ({ page }) => {
  await page.goto("/");
  const canvas = page.getByRole("img", { name: "Example timeline and alert" }).locator("canvas");
  await expect(canvas).toHaveAttribute("width", "380");
  await expect(canvas).toHaveAttribute("height", "440");
  await page
    .getByRole("group", { name: "Overlay to position" })
    .getByRole("button", { name: "Alerts", exact: true })
    .click();
  await expect(canvas).toHaveAttribute("width", "560");
  await expect
    .poll(async () =>
      canvas.evaluate((element) => {
        if (!(element instanceof HTMLCanvasElement)) {
          return [];
        }
        const context = element.getContext("2d");
        return [
          context?.getImageData(1, 2, 1, 1).data[3],
          context?.getImageData(1, 60, 1, 1).data[3],
        ];
      }),
    )
    .toEqual([0, 0]);
});

for (const surface of ["timeline", "alerts"] as const) {
  test(`previews the hidden ${surface} surface without enabling live output`, async ({ page }) => {
    await installSurfaceHost(page);
    await page.goto("/");
    await page.getByRole("switch", { name: "Timeline" }).click();
    await page.getByRole("switch", { name: "Alerts" }).click();
    await sendInput(page, { kind: "spikeCounts", live: 5, imported: 0 });
    await page
      .getByRole("group", { name: "Overlay to position" })
      .getByRole("button", { name: surface === "timeline" ? "Timeline" : "Alerts", exact: true })
      .click();
    await page.getByRole("button", { name: "Show in game", exact: true }).click();
    await expect.poll(async () => (await surfaceFrame(page, surface)).height).toBeGreaterThan(2);
    expect((await surfaceFrame(page, surface)).preview).toBe(true);
    await expect(page.getByRole("switch", { name: "Timeline" })).toHaveAttribute(
      "aria-checked",
      "false",
    );
    await expect(page.getByRole("switch", { name: "Alerts" })).toHaveAttribute(
      "aria-checked",
      "false",
    );
  });
}

test("persists overlay section visibility independently", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("switch", { name: "Timeline" }).click();
  await chooseSetting(page, "Overlay timeline density", "Compact");
  await page.reload();
  await expect(page.getByRole("switch", { name: "Timeline" })).toHaveAttribute(
    "aria-checked",
    "false",
  );
  await expect(page.getByRole("switch", { name: "Alerts" })).toHaveAttribute(
    "aria-checked",
    "true",
  );
  await expect(page.getByRole("combobox", { name: "Overlay timeline density" })).toHaveText(
    "Compact",
  );
});

// Verify the entire request, error and restoration sequence.
test("saves text scale independently of window width and reports rejection", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    globalThis.scaleMessages = messages;
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => messages.push(message),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  const preview = page.getByRole("img", { name: "Example timeline and alert" }).locator("canvas");
  await expect(preview).toHaveCSS("width", "380px");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "scale-fixture" } }),
    ),
  );
  await chooseSetting(page, "Text and icon scale", "125%");
  await expect(preview).toHaveCSS("width", "380px");
  await expect
    .poll(async () => page.evaluate(() => String(globalThis.scaleMessages)))
    .toContain("rangbot:scale:125");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "scaleStatus", ok: false } }),
    ),
  );
  await expect(
    page.getByText("Could not resize the overlay. Check its position and displays."),
  ).toBeVisible();
  await page.reload();
  await expect(page.getByRole("combobox", { name: "Text and icon scale" })).toHaveText("125%");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "scale-fixture-2" } }),
    ),
  );
  await expect
    .poll(async () => page.evaluate(() => String(globalThis.scaleMessages)))
    .toContain("rangbot:scale:125");
});

test("persists independent language and speech preferences across reloads", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("tab", { name: "Content language" }).click();
  await chooseSetting(page, "Encounter language", "한국어");
  await page.getByRole("tab", { name: "Audio" }).click();
  await page.getByRole("switch", { name: "Speech" }).click();
  await page.getByRole("tab", { name: "App settings", exact: true }).click();
  await chooseSetting(page, "Interface language", "한국어");
  await page.reload();
  await page.getByRole("tab", { name: "오디오" }).click();
  await expect(page.getByRole("switch", { name: "음성" })).not.toBeChecked();
  await page.getByRole("tab", { name: "콘텐츠 언어" }).click();
  await expect(page.getByRole("combobox", { name: "전투 콘텐츠 언어" })).toHaveText("한국어");
  await page.getByRole("tab", { name: "앱 설정", exact: true }).click();
  await expect(page.getByRole("combobox", { name: "화면 언어" })).toHaveText("한국어");
});

for (const { mode, text, sound } of [
  { mode: "Sound + text", text: true, sound: true },
  { mode: "Sound only", text: false, sound: true },
  { mode: "Text only", text: true, sound: false },
  { mode: "None", text: false, sound: false },
]) {
  test(`applies ${mode} to live alerts after reloading`, async ({ page }) => {
    await installSurfaceHost(page);
    await page.addInitScript(() => {
      HTMLMediaElement.prototype.play = async function () {
        document.body.dataset.playedCue = this.src;
      };
    });
    await page.goto("/");
    await page.getByRole("tab", { name: "Audio" }).click();
    await chooseSetting(page, "Alert output", mode);
    await page.reload();
    await page.getByRole("tab", { name: "Audio" }).click();
    await expect(page.getByRole("combobox", { name: "Alert output" })).toHaveText(mode);

    const sourceId = "alert-output";
    await sendInput(page, { kind: "inputStarted", sourceId });
    await sendInput(page, {
      kind: "zoneSnapshot",
      sourceId,
      sequence: 1,
      elapsedMs: 0,
      zoneId: "86",
    });
    await sendInput(page, {
      kind: "log",
      sourceId,
      sequence: 2,
      elapsedMs: 10,
      imported: false,
      line: "[12:00:00.010] ChatLog 00:0038::rangbot grid",
    });
    await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
    await page.getByRole("tab", { name: "Plugin Log", exact: true }).click();
    await expect(
      page
        .getByRole("list", { name: "Recent alerts" })
        .getByRole("listitem")
        .filter({ hasText: "gridDiagram" }),
    ).toBeVisible();
    await expect.poll(async () => (await surfaceFrame(page, "alerts")).height > 2).toBe(text);
    if (sound) {
      await expect(page.locator("body")).toHaveAttribute("data-played-cue", /alert.*\.webm$/);
    } else {
      await expect(page.locator("body")).not.toHaveAttribute("data-played-cue", /.+/);
    }
  });
}

for (const version of [1, 99]) {
  test(`preserves unsupported settings version ${version} when a preference changes`, async ({
    page,
  }) => {
    const raw = `version = ${version}\nuiLanguage = "future"`;
    await page.addInitScript((original) => localStorage.setItem("rangbot.settings", original), raw);
    await page.goto("/");
    await page.getByRole("tab", { name: "Content language" }).click();
    await expect(
      page.getByText("Settings could not be loaded or saved. Changes may not persist."),
    ).toBeVisible();
    await page.getByRole("tab", { name: "App settings", exact: true }).click();
    await chooseSetting(page, "Interface language", "한국어");
    await expect
      .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
      .toBe(raw);
  });
}

test("preserves corrupt settings while keyboard choices remain usable", async ({ page }) => {
  const raw = "[broken";
  await page.addInitScript((original) => localStorage.setItem("rangbot.settings", original), raw);
  await page.goto("/");
  await page.getByRole("tab", { name: "App settings", exact: true }).click();
  await page.getByRole("combobox", { name: "Interface language" }).press("Enter");
  await page.keyboard.press("ArrowDown");
  await page.keyboard.press("Enter");
  await expect(page.locator("html")).toHaveAttribute("lang", "ko");
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toBe(raw);
});

test("keeps previously saved settings when a later write fails", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("tab", { name: "Audio" }).click();
  await page.getByRole("switch", { name: "Speech" }).click();
  const saved = await page.evaluate(() => localStorage.getItem("rangbot.settings"));
  await page.evaluate(() => {
    Storage.prototype.setItem = () => {
      throw new Error("Quota exceeded");
    };
  });
  await page.getByRole("switch", { name: "Speech" }).click();
  await expect(page.getByRole("switch", { name: "Speech" })).toBeChecked();
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toBe(saved);
  await expect(
    page.getByText("Settings could not be loaded or saved. Changes may not persist."),
  ).toBeVisible();
});

test("reports storage write failures while retaining the active choice", async ({ page }) => {
  await page.addInitScript(() => {
    Storage.prototype.setItem = () => {
      throw new Error("Storage unavailable");
    };
  });
  await page.goto("/");
  await page.getByRole("tab", { name: "Audio" }).click();
  await page.getByRole("switch", { name: "Speech" }).click();
  await expect(page.getByRole("switch", { name: "Speech" })).not.toBeChecked();
  await expect(
    page.getByText("Settings could not be loaded or saved. Changes may not persist."),
  ).toBeVisible();
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Plugin Log" }).click();
  await expect(
    page.getByRole("listitem").filter({ hasText: "Settings could not be loaded or saved." }),
  ).toBeVisible();
});

test("reports an unavailable storage service without stopping the app", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "localStorage", {
      configurable: true,
      get: () => {
        throw new Error("Storage unavailable");
      },
    });
  });
  await page.goto("/");
  await expect(
    page.getByText("Settings could not be loaded or saved. Changes may not persist."),
  ).toBeVisible();
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Encounter data loaded.")).toBeVisible();
});

test("saves a positioned overlay and requests restoration on the next connection", async ({
  page,
}) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    globalThis.positionMessages = messages;
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => messages.push(message),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: {
          enabled: false,
          kind: "positionStatus",
          surface: "timeline",
          position: { left: -1200, top: 45 },
        },
      }),
    ),
  );
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toContain("left = -1200");
  await page.reload();
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "position-fixture" } }),
    ),
  );
  await expect
    .poll(async () => page.evaluate(() => String(globalThis.positionMessages)))
    .toContain("rangbot:position:set:-1200,45");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: { kind: "positionRestore", surface: "timeline", ok: false },
      }),
    ),
  );
  await expect(
    page.getByText(
      "The saved overlay position is unavailable. Move the overlay to a visible monitor.",
    ),
  ).toBeVisible();
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toContain("left = -1200");
});

for (const failedSurface of ["timeline", "alerts"]) {
  test(`keeps ${failedSurface} errors until that surface recovers`, async ({ page }) => {
    await installSurfaceHost(page);
    await page.goto("/");
    const warning = page.getByText(
        "The saved overlay position is unavailable. Move the overlay to a visible monitor.",
      ),
      otherSurface = failedSurface === "timeline" ? "alerts" : "timeline";
    await page.evaluate(
      ({ failed, other }) => {
        globalThis.dispatchEvent(
          new MessageEvent("message", {
            data: { kind: "positionRestore", surface: failed, ok: false },
          }),
        );
        globalThis.dispatchEvent(
          new MessageEvent("message", {
            data: { kind: "positionRestore", surface: other, ok: true },
          }),
        );
      },
      { failed: failedSurface, other: otherSurface },
    );
    await expect(warning).toContainText(failedSurface === "timeline" ? "Timeline" : "Alerts");
    await page.evaluate(
      (surface) =>
        globalThis.dispatchEvent(
          new MessageEvent("message", { data: { kind: "positionRestore", surface, ok: true } }),
        ),
      failedSurface,
    );
    await expect(warning).toHaveCount(0);
  });
}

test("keeps ACT light even with a dark system and a saved dark preference", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "dark" });
  await page.addInitScript(() => localStorage.setItem("rangbot.act.theme", "dark"));
  await page.goto("/");
  await expect(page.getByRole("switch", { name: "Dark mode" })).toHaveCount(0);
  await expect(page.locator("html")).toHaveCSS("color-scheme", "light");
  await page.reload();
  await expect(page.locator("html")).toHaveCSS("color-scheme", "light");
});

test("fits narrow navigation and keeps language names pronounceable in both languages", async ({
  page,
}) => {
  await page.setViewportSize({ width: 320, height: 740 });
  await page.goto("/");
  const checkNarrow = async (
    navigation: string,
    diagnostics: string,
    appSettings: string,
    label: string,
  ) => {
    const sidebar = page.getByRole("tablist", { name: navigation, exact: true });
    const tab = sidebar.getByRole("tab", { name: diagnostics, exact: true });
    expect(
      await tab.evaluate((element) => {
        const content = document.createRange();
        content.selectNodeContents(element);
        return content.getBoundingClientRect().right <= element.getBoundingClientRect().right;
      }),
    ).toBe(true);
    await page.getByRole("tab", { name: appSettings, exact: true }).click();
    const selector = page.getByRole("combobox", { name: label, exact: true });
    await selector.press("Enter");
    const korean = page
      .getByRole("option", { name: "한국어" })
      .getByText("한국어", { exact: true });
    await expect(korean).toHaveAttribute("lang", "ko");
    await page.keyboard.press("Escape");
    await expect(selector).toBeFocused();
  };
  await checkNarrow("Plugin sections", "Diagnostics", "App settings", "Interface language");
  await chooseSetting(page, "Interface language", "한국어");
  await checkNarrow("플러그인 화면", "진단", "앱 설정", "화면 언어");
  await expect(
    page.getByRole("combobox", { name: "화면 언어" }).getByText("한국어"),
  ).toHaveAttribute("lang", "ko");
  await expect(page.locator("html")).toHaveCSS("color-scheme", "light");
});

for (const { width, height, dark } of [
  { width: 800, height: 500, dark: false },
  { width: 960, height: 600, dark: true },
  { width: 1200, height: 700, dark: false },
]) {
  test(`shows overlay actions and canvas in the initial ${width}×${height} viewport`, async ({
    page,
  }) => {
    await page.setViewportSize({ width, height });
    await page.goto("/");
    const target = page.getByRole("group", { name: "Overlay to position" });
    const canvas = page.getByRole("img", { name: "Example timeline and alert" }).locator("canvas");
    await expect(target).toBeInViewport({ ratio: 1 });
    await expect(page.getByRole("button", { name: "Show in game" })).toBeInViewport({ ratio: 1 });
    await expect(page.getByRole("button", { name: "Move / resize overlay" })).toBeInViewport({
      ratio: 1,
    });
    await expect(canvas).toHaveAttribute("width", "380");
    await expect(canvas).toBeInViewport({ ratio: 0.12 });
    const panel = page.getByRole("tabpanel", { name: "Encounter", exact: true });
    expect(await panel.evaluate((element) => element.scrollWidth <= element.clientWidth)).toBe(
      true,
    );
    if (width >= 960) {
      // The first 120 canvas pixels include the heading and a complete timeline row.
      await expect(canvas).toBeInViewport({ ratio: 120 / 440 });
      await expect
        .poll(async () =>
          canvas.evaluate((element: HTMLCanvasElement) => {
            // Look for dark foreground in the label column below the header on the light canvas.
            const pixels = element.getContext("2d")?.getImageData(34, 48, 150, 72).data;
            return pixels?.some(
              (red, index) => index % 4 === 0 && red < 90 && (pixels[index + 3] ?? 0) > 160,
            );
          }),
        )
        .toBe(true);
    }
    if (width >= 1200) {
      await expect(page.getByRole("combobox", { name: "Text and icon scale" })).toBeInViewport({
        ratio: 1,
      });
    }
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(width);
    if (dark) {
      await chooseSetting(page, "Overlay style", "Dark");
      await expect(canvas).toBeInViewport({ ratio: 0.12 });
    }
  });
}

test("keeps audio preferences when alert output temporarily excludes sound", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("tab", { name: "Audio", exact: true }).click();
  const voice = page.getByRole("switch", { name: "Speech", exact: true });
  const effects = page.getByRole("switch", { name: "Sound effects", exact: true });
  await voice.click();
  await chooseSetting(page, "Alert output", "Text only");
  await expect(voice).toBeDisabled();
  await expect(effects).toBeDisabled();
  await chooseSetting(page, "Alert output", "Sound + text");
  await expect(voice).toBeEnabled();
  await expect(voice).not.toBeChecked();
  await expect(effects).toBeChecked();
});

test("shows shared encounter controls and app-wide language controls on their own pages", async ({
  page,
}) => {
  await page.goto("/");
  const encounter = page.getByRole("tabpanel", { name: "Encounter", exact: true });
  const appSettings = page.getByRole("tabpanel", { name: "App settings", exact: true });
  await expect(encounter.getByText("Applies to all encounters.")).toBeVisible();
  await expect(encounter.getByRole("combobox", { name: "Game log language" })).toHaveCount(0);
  await encounter.getByRole("tab", { name: "Content language", exact: true }).click();
  await expect(encounter.getByRole("combobox", { name: "Encounter language" })).toBeVisible();
  await encounter.getByRole("tab", { name: "Combat strategies", exact: true }).click();
  await expect(encounter.getByText("Applies to all encounters.")).toHaveCount(0);
  await page.getByRole("tab", { name: "App settings", exact: true }).click();
  await expect(appSettings.getByRole("combobox")).toHaveCount(2);
  await expect(appSettings.getByRole("combobox", { name: "Interface language" })).toBeVisible();
  await chooseSetting(page, "Game log language", "English");
  await expect(appSettings.getByRole("combobox", { name: "Game log language" })).toHaveText(
    "English",
  );
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toContain('logLanguage = "en"');
});

test.describe("system language preferences", () => {
  test.use({ locale: "ko-KR" });

  test("defaults to Korean and keeps the automatic choices selectable after reload", async ({
    page,
  }) => {
    await page.goto("/");
    await expect(page.locator("html")).toHaveAttribute("lang", "ko");
    await page.getByRole("tab", { name: "콘텐츠 언어", exact: true }).click();
    await expect(page.getByRole("combobox", { name: "전투 콘텐츠 언어" })).toHaveText(
      "화면 언어 따르기",
    );
    await page.getByRole("tab", { name: "앱 설정", exact: true }).click();
    await expect(page.getByRole("combobox", { name: "화면 언어" })).toHaveText("시스템 언어");
    await chooseSetting(page, "화면 언어", "English");
    await expect(page.locator("html")).toHaveAttribute("lang", "en");
    await page.reload();
    await expect(page.locator("html")).toHaveAttribute("lang", "en");
    await page.getByRole("tab", { name: "App settings", exact: true }).click();
    await chooseSetting(page, "Interface language", "System language");
    await expect(page.locator("html")).toHaveAttribute("lang", "ko");
    await expect
      .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
      .toContain('uiLanguage = "system"');
  });
});

test("uses the current FFXIV language and leaves a manual choice fixed", async ({ page }) => {
  await installSurfaceHost(page);
  await page.goto("/");
  await page.getByRole("tab", { name: "App settings", exact: true }).click();
  const language = page.getByRole("combobox", { name: "Game log language" });
  await expect(language).toHaveText("Follow FFXIV plugin");
  await expect(page.getByText("Unspecified", { exact: true })).toBeVisible();
  await sendInput(page, { kind: "inputStarted", sourceId: "language-first", logLanguage: "ko" });
  await expect(page.getByText("Detected Korean", { exact: true })).toBeVisible();

  await test.step("manual choice overrides the observed language", async () => {
    await chooseSetting(page, "Game log language", "English");
    await sendInput(page, { kind: "inputStarted", sourceId: "language-second", logLanguage: "ko" });
    await expect(language).toHaveText("English");
    await expect(page.getByText("Detected Korean", { exact: true })).toHaveCount(0);
    await chooseSetting(page, "Game log language", "Follow FFXIV plugin");
    await expect(page.getByText("Detected Korean", { exact: true })).toBeVisible();
  });

  await sendInput(page, { kind: "inputStarted", sourceId: "language-third", logLanguage: null });
  await sendInput(page, {
    kind: "spikeCounts",
    live: 0,
    imported: 0,
    gameLogLanguage: { sourceId: "language-second", locale: "fr" },
  });
  await expect(page.getByText("Unspecified", { exact: true })).toBeVisible();
  await sendInput(page, {
    kind: "spikeCounts",
    live: 0,
    imported: 0,
    gameLogLanguage: { sourceId: "language-third", locale: "ja" },
  });
  await expect(page.getByText("Detected Japanese", { exact: true })).toBeVisible();
  await sendInput(page, {
    kind: "sourceLost",
    sourceId: "language-third",
    elapsedMs: 1,
    sequence: 1,
  });
  await expect(page.getByText("Unspecified", { exact: true })).toBeVisible();
});

test("shows keyboard labels and opens the connection check from compact navigation", async ({
  page,
}) => {
  await page.setViewportSize({ width: 320, height: 500 });
  await page.goto("/");
  await page.keyboard.press("Tab");
  const tab = page.getByRole("tab", { name: "Encounter", exact: true });
  await expect(tab).toBeFocused();
  await expect(tab.getByText("Encounter")).toBeInViewport({ ratio: 1 });
  await page.keyboard.press("Tab");
  const status = page.getByRole("button", { name: /Diagnostics · Waiting for ACT/ });
  await expect(status).toBeFocused();
  await expect(status.getByText(/Waiting for ACT/)).toBeInViewport({ ratio: 1 });
  await page.keyboard.press("Enter");
  await expect(page.getByRole("tab", { name: "Full Test", selected: true })).toBeVisible();
});

test("fits long translated values inside the trigger and its menu", async ({ page }) => {
  await page.setViewportSize({ width: 800, height: 500 });
  await page.goto("/");
  const check = async (label: string, value: string) => {
    const trigger = page.getByRole("combobox", { name: label, exact: true });
    await expect(trigger).toHaveText(value);
    expect(await trigger.evaluate((node) => node.scrollWidth <= node.clientWidth)).toBe(true);
    await trigger.click();
    const option = page.getByRole("option", { name: value, exact: true });
    await expect(option).toBeVisible();
    expect(await option.evaluate((node) => node.scrollWidth <= node.clientWidth)).toBe(true);
    await page.keyboard.press("Escape");
  };
  await page.getByRole("button", { name: "Advanced timeline settings" }).click();
  await check("Countdown decimals", "Under 10 seconds");
  await page.getByRole("tab", { name: "Content language" }).click();
  await check("Encounter language", "Follow interface language");
});

test("redraws identical game samples after leaving or expiry without live input", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.clock.install();
  await page.goto("/");
  await sendInput(page, { kind: "spikeCounts", live: 0, imported: 0 });
  const sample = page.getByRole("button", { name: "Show in game" });
  const readId = async () => (await surfaceFrame(page, "timeline")).frameId;
  await sample.click();
  await expect.poll(readId).toBeGreaterThan(0);
  const first = await readId();
  await page.getByRole("tab", { name: "App settings", exact: true }).click();
  await page.getByRole("tab", { name: "Encounter", exact: true }).click();
  await sample.click();
  await expect.poll(readId).toBeGreaterThan(first);
  const second = await readId();
  await page.clock.fastForward(4500);
  await sample.click();
  await expect.poll(readId).toBeGreaterThan(second);
});
