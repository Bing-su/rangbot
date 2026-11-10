import { expect, test } from "@playwright/test";

for (const width of [320, 640, 1100]) {
  test(`renders actual R12S choice paths at ${width}px`, async ({ page }) => {
    const errors: string[] = [];
    page.on("pageerror", (error) => errors.push(error.message));
    await page.setViewportSize({ width: width + 16, height: 480 });
    await page.goto(`/tests/browser/choice-canvas.html?width=${width}`);
    await expect(page.locator("canvas")).toHaveAttribute("data-ready", "true");
    await page.locator("canvas").screenshot({ path: `.cache/choice-${width}.png` });
    await page.goto(`/tests/browser/choice-canvas.html?width=${width}&selected`);
    await expect(page.locator("canvas")).toHaveAttribute("data-ready", "true");
    await page.locator("canvas").screenshot({ path: `.cache/choice-selected-${width}.png` });
    expect(errors).toEqual([]);
  });
}
