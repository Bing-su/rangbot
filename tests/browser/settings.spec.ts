/* oxlint-disable one-var -- Pixel coordinates and colors verify the rendered preview. */
import { expect, test } from "@playwright/test";

test("reports an unavailable overlay preview", async ({ page }) => {
  await page.addInitScript(() => {
    // Keep the browser's null failure value explicit.
    // oxlint-disable-next-line arrow-body-style
    HTMLCanvasElement.prototype.getContext = (() => {
      // Simulate the browser's unavailable-canvas return value.
      // oxlint-disable-next-line unicorn/no-null
      return null;
    }) as typeof HTMLCanvasElement.prototype.getContext;
  });
  await page.goto("/");
  await expect(page.getByText("Could not display the overlay preview.")).toBeVisible();
});

test("previews and persists the overlay style", async ({ page }) => {
  await page.goto("/");
  const preview = page
      .getByRole("img", {
        name: "Example overlay with timeline and movement alert",
      })
      .locator("canvas"),
    group = page.getByRole("group", { name: "Overlay style" }),
    pixel = () =>
      preview.evaluate((canvas: HTMLCanvasElement) => [
        ...(canvas.getContext("2d")?.getImageData(0, 0, 1, 1).data ?? []),
      ]);
  await expect.poll(pixel).toEqual([248, 250, 252, 255]);
  await group.getByRole("button", { name: "Dark" }).click();
  await expect.poll(pixel).toEqual([23, 33, 43, 255]);
  await expect
    .poll(() => page.evaluate(() => localStorage.getItem("cactbot3.settings")))
    .toContain('overlayStyle = "dark"');
  await page.reload();
  await expect(
    page.getByRole("group", { name: "Overlay style" }).getByRole("button", { name: "Dark" }),
  ).toHaveAttribute("aria-pressed", "true");
  await expect.poll(pixel).toEqual([23, 33, 43, 255]);
});

test("persists overlay section visibility independently", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("button", { name: "Timeline" }).click();
  await page
    .getByRole("group", { name: "Overlay timeline density" })
    .getByRole("button", { name: "Compact" })
    .click();
  await page.reload();
  await expect(page.getByRole("button", { name: "Timeline" })).toHaveAttribute(
    "aria-pressed",
    "false",
  );
  await expect(page.getByRole("button", { name: "Alerts" })).toHaveAttribute(
    "aria-pressed",
    "true",
  );
  await expect(page.getByRole("button", { name: "Compact" })).toHaveAttribute(
    "aria-pressed",
    "true",
  );
});

// Verify the entire request, error and restoration sequence.
// oxlint-disable-next-line max-statements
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
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "scale-fixture" } }),
    ),
  );
  await page
    .getByRole("group", { name: "Game overlay size" })
    .getByRole("button", { name: "125%" })
    .click();
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "scaleMessages"))))
    .toContain("cactbot3:scale:125");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "scaleStatus", ok: false } }),
    ),
  );
  await expect(
    page.getByText("Could not resize the overlay. Check its position and displays."),
  ).toBeVisible();
  await page.reload();
  await expect(page.getByRole("button", { name: "125%" })).toHaveAttribute("aria-pressed", "true");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "scale-fixture-2" } }),
    ),
  );
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "scaleMessages"))))
    .toContain("cactbot3:scale:125");
});

test("persists independent language and speech preferences across reloads", async ({ page }) => {
  await page.goto("/");
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await page.getByRole("button", { name: "Mute speech" }).click();
  await page
    .getByRole("group", { name: "Interface language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await page.reload();
  await expect(page.getByRole("button", { name: "음성 켜기" })).toBeVisible();
  await expect(
    page.getByRole("group", { name: "화면 언어" }).getByRole("button", { name: "한국어" }),
  ).toHaveAttribute("aria-pressed", "true");
  await expect(
    page.getByRole("group", { name: "전투 콘텐츠 언어" }).getByRole("button", { name: "한국어" }),
  ).toHaveAttribute("aria-pressed", "true");
});

test("preserves unsupported settings even when the user changes a preference", async ({ page }) => {
  const raw = 'version = 99\nuiLanguage = "future"';
  await page.addInitScript((original) => localStorage.setItem("cactbot3.settings", original), raw);
  await page.goto("/");
  await expect(
    page.getByText("Settings could not be loaded or saved. Changes may not persist."),
  ).toBeVisible();
  await page
    .getByRole("group", { name: "Interface language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await expect.poll(() => page.evaluate(() => localStorage.getItem("cactbot3.settings"))).toBe(raw);
});

test("preserves corrupt settings while keyboard choices remain usable", async ({ page }) => {
  const raw = "[broken";
  await page.addInitScript((original) => localStorage.setItem("cactbot3.settings", original), raw);
  await page.goto("/");
  const choice = page
    .getByRole("group", { name: "Interface language" })
    .getByRole("button", { name: "한국어" });
  await choice.focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("html")).toHaveAttribute("lang", "ko");
  await expect.poll(() => page.evaluate(() => localStorage.getItem("cactbot3.settings"))).toBe(raw);
});

test("keeps previously saved settings when a later write fails", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("button", { name: "Mute speech" }).click();
  const saved = await page.evaluate(() => localStorage.getItem("cactbot3.settings"));
  await page.evaluate(() => {
    Storage.prototype.setItem = () => {
      throw new Error("Quota exceeded");
    };
  });
  await page.getByRole("button", { name: "Enable speech" }).click();
  await expect(page.getByRole("button", { name: "Mute speech" })).toBeVisible();
  await expect
    .poll(() => page.evaluate(() => localStorage.getItem("cactbot3.settings")))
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
  await page.getByRole("button", { name: "Mute speech" }).click();
  await expect(page.getByRole("button", { name: "Enable speech" })).toBeVisible();
  await expect(
    page.getByText("Settings could not be loaded or saved. Changes may not persist."),
  ).toBeVisible();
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
  await expect(page.getByRole("heading", { name: "Instruction preview" })).toBeVisible();
});

test("migrates version-one settings in memory and writes the current version on a change", async ({
  page,
}) => {
  await page.goto("/");
  const raw = 'version = 1\nuiLanguage = "ko"\ncontentLanguage = "en"\nlogLanguage = "unknown"';
  await page.evaluate((value) => localStorage.setItem("cactbot3.settings", value), raw);
  await page.reload();
  await expect(
    page.getByRole("group", { name: "화면 언어" }).getByRole("button", { name: "한국어" }),
  ).toHaveAttribute("aria-pressed", "true");
  expect(await page.evaluate(() => localStorage.getItem("cactbot3.settings"))).toBe(raw);
  await page.getByRole("button", { name: "음성 끄기" }).click();
  await expect
    .poll(() => page.evaluate(() => localStorage.getItem("cactbot3.settings")))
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
    .poll(() => page.evaluate(() => localStorage.getItem("cactbot3.settings")))
    .toContain("left = -1200");
  await page.reload();
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "position-fixture" } }),
    ),
  );
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "positionMessages"))))
    .toContain("cactbot3:position:set:-1200,45");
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
    .poll(() => page.evaluate(() => localStorage.getItem("cactbot3.settings")))
    .toContain("left = -1200");
});
