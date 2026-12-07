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
      info = navigation.getByRole("tab", { name: "Info", exact: true });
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
    await expect(info).toBeInViewport();
    const panel = page.getByRole("tabpanel", { name: "Diagnostics", exact: true });
    await panel.evaluate((element) => {
      element.scrollTop = element.scrollHeight;
    });
    expect(await panel.evaluate((element) => element.scrollTop)).toBeGreaterThan(0);
    expect(await navigation.boundingBox()).toEqual(originalBounds);
    await expect(info).toBeInViewport();
    expect(await page.evaluate(() => document.documentElement.scrollHeight)).toBe(viewport.height);
    await info.click();
    expect(await navigation.boundingBox()).toEqual(originalBounds);
  });
}

test("gives navigation hover feedback and preserves keyboard focus", async ({ page }) => {
  await page.goto("/");
  const navigation = page.getByRole("tablist", { name: "Plugin sections", exact: true });
  const common = navigation.getByRole("tab", { name: "Common", exact: true });
  const settings = navigation.getByRole("tab", { name: "Encounter", exact: true });
  const background = await common.evaluate((element) => getComputedStyle(element).backgroundColor);
  await common.hover();
  await expect(common).not.toHaveCSS("background-color", background);
  await expect(common).toHaveCSS("cursor", "pointer");
  const selectedBackground = await settings.evaluate(
    (element) => getComputedStyle(element).backgroundColor,
  );
  await settings.hover();
  await expect(settings).not.toHaveCSS("background-color", selectedBackground);
  await settings.focus();
  await page.keyboard.press("ArrowUp");
  await expect(common).toBeFocused();
  await expect(common).toHaveCSS("outline-style", "solid");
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
  await page.getByRole("tab", { name: "Language" }).click();
  await chooseSetting(page, "Encounter language", "한국어");
  await page.getByRole("tab", { name: "Audio" }).click();
  await page.getByRole("switch", { name: "Speech" }).click();
  await page.getByRole("tab", { name: "Language" }).click();
  await page.getByRole("tab", { name: "Common", exact: true }).click();
  await chooseSetting(page, "Interface language", "한국어");
  await page.reload();
  await page.getByRole("tab", { name: "오디오" }).click();
  await expect(page.getByRole("switch", { name: "음성" })).not.toBeChecked();
  await page.getByRole("tab", { name: "언어" }).click();
  await expect(page.getByRole("combobox", { name: "전투 콘텐츠 언어" })).toHaveText("한국어");
  await page.getByRole("tab", { name: "공통", exact: true }).click();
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
    await page.getByRole("tab", { name: "Language" }).click();
    await expect(
      page.getByText("Settings could not be loaded or saved. Changes may not persist."),
    ).toBeVisible();
    await page.getByRole("tab", { name: "Common", exact: true }).click();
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
  await page.getByRole("tab", { name: "Language" }).click();
  await page.getByRole("tab", { name: "Common", exact: true }).click();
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
    await expect(warning).toBeVisible();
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
    language: string,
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
    await page.getByRole("tab", { name: language }).click();
    const selector = page.getByRole("combobox", { name: label, exact: true });
    await selector.press("Enter");
    const korean = page
      .getByRole("option", { name: "한국어" })
      .getByText("한국어", { exact: true });
    await expect(korean).toHaveAttribute("lang", "ko");
    await page.keyboard.press("Escape");
    await expect(selector).toBeFocused();
  };
  await checkNarrow("Plugin sections", "Diagnostics", "Common", "Interface language");
  await chooseSetting(page, "Interface language", "한국어");
  await checkNarrow("플러그인 화면", "진단", "공통", "화면 언어");
  await expect(
    page.getByRole("combobox", { name: "화면 언어" }).getByText("한국어"),
  ).toHaveAttribute("lang", "ko");
  await expect(page.locator("html")).toHaveCSS("color-scheme", "light");
});
