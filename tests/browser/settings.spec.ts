import { expect, test } from "@playwright/test";

import { chooseSetting } from "./settings-controls";

test("keeps the area behind overlay timeline and alert transparent", async ({ page }) => {
  await page.goto("/");
  const canvas = page.getByRole("img", { name: "Example timeline and alert" }).locator("canvas");
  await expect(canvas).toHaveAttribute("width", "380");
  await expect(canvas).toHaveAttribute("height", "440");
  await expect
    .poll(async () =>
      canvas.evaluate((element) => {
        if (!(element instanceof HTMLCanvasElement)) {
          return [];
        }
        const context = element.getContext("2d");
        return [
          context?.getImageData(252, 2, 1, 1).data[3],
          context?.getImageData(300, 60, 1, 1).data[3],
        ];
      }),
    )
    .toEqual([0, 0]);
});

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
test("saves overlay size and reports a rejected resize", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "scaleMessages", messages);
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
  await expect(preview).toHaveCSS("width", "200px");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "scale-fixture" } }),
    ),
  );
  await chooseSetting(page, "Game overlay size", "125%");
  await expect(preview).toHaveCSS("width", "250px");
  await expect
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "scaleMessages"))))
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
  await expect(page.getByRole("combobox", { name: "Game overlay size" })).toHaveText("125%");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "scale-fixture-2" } }),
    ),
  );
  await expect
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "scaleMessages"))))
    .toContain("rangbot:scale:125");
});

test("persists independent language and speech preferences across reloads", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("tab", { name: "Language" }).click();
  await chooseSetting(page, "Encounter language", "한국어");
  await page.getByRole("tab", { name: "Audio" }).click();
  await page.getByRole("switch", { name: "Speech" }).click();
  await page.getByRole("tab", { name: "Language" }).click();
  await chooseSetting(page, "Interface language", "한국어");
  await page.reload();
  await page.getByRole("tab", { name: "오디오" }).click();
  await expect(page.getByRole("switch", { name: "음성" })).not.toBeChecked();
  await page.getByRole("tab", { name: "언어" }).click();
  await expect(page.getByRole("combobox", { name: "화면 언어" })).toHaveText("한국어");
  await expect(page.getByRole("combobox", { name: "전투 콘텐츠 언어" })).toHaveText("한국어");
});

test("preserves unsupported settings even when the user changes a preference", async ({ page }) => {
  const raw = 'version = 99\nuiLanguage = "future"';
  await page.addInitScript((original) => localStorage.setItem("rangbot.settings", original), raw);
  await page.goto("/");
  await page.getByRole("tab", { name: "Language" }).click();
  await expect(
    page.getByText("Settings could not be loaded or saved. Changes may not persist."),
  ).toBeVisible();
  await chooseSetting(page, "Interface language", "한국어");
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toBe(raw);
});

test("preserves corrupt settings while keyboard choices remain usable", async ({ page }) => {
  const raw = "[broken";
  await page.addInitScript((original) => localStorage.setItem("rangbot.settings", original), raw);
  await page.goto("/");
  await page.getByRole("tab", { name: "Language" }).click();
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

test("migrates version-one settings in memory and writes the current version on a change", async ({
  page,
}) => {
  await page.goto("/");
  const raw = 'version = 1\nuiLanguage = "ko"\ncontentLanguage = "en"\nlogLanguage = "unknown"';
  await page.evaluate((value) => localStorage.setItem("rangbot.settings", value), raw);
  await page.reload();
  await page.getByRole("tab", { name: "언어" }).click();
  await expect(page.getByRole("combobox", { name: "화면 언어" })).toHaveText("한국어");
  expect(await page.evaluate(() => localStorage.getItem("rangbot.settings"))).toBe(raw);
  await page.getByRole("tab", { name: "오디오" }).click();
  await page.getByRole("switch", { name: "음성" }).click();
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toContain("version = 9");
});

test("saves a positioned overlay and requests restoration on the next connection", async ({
  page,
}) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "positionMessages", messages);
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
        data: { enabled: false, kind: "positionStatus", position: { left: -1200, top: 45 } },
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
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "positionMessages"))))
    .toContain("rangbot:position:set:-1200,45");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "positionRestore", ok: false } }),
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

test("uses the system theme until a dark mode preference is saved", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "dark" });
  await page.goto("/");
  const theme = page.getByRole("switch", { name: "Dark mode" });
  await expect(theme).toBeChecked();
  await expect(page.locator("html")).toHaveCSS("color-scheme", "dark");
  await theme.press("Space");
  await expect(page.locator("html")).toHaveCSS("color-scheme", "light");
  await page.reload();
  await expect(theme).not.toBeChecked();
  await expect(page.locator("html")).toHaveCSS("color-scheme", "light");
});

test("fits narrow navigation and keeps language names pronounceable in both themes", async ({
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
  await checkNarrow("Plugin sections", "Diagnostics", "Language", "Interface language");
  await chooseSetting(page, "Interface language", "한국어");
  await page.getByRole("switch", { name: "다크 모드" }).press("Space");
  await checkNarrow("플러그인 화면", "진단", "언어", "화면 언어");
  await expect(
    page.getByRole("combobox", { name: "화면 언어" }).getByText("한국어"),
  ).toHaveAttribute("lang", "ko");
  await expect(page.locator("html")).toHaveCSS("color-scheme", "dark");
});
