import { expect, test } from "@playwright/test";
import { z } from "zod";

import { sourceUrl } from "./servers";

test.use({ baseURL: sourceUrl });

for (const width of [320, 640, 1100]) {
  test(`renders actual R12S choice paths at ${width}px`, async ({ page }) => {
    const errors: string[] = [];
    page.on("pageerror", (error) => errors.push(error.message));
    await page.addInitScript(() => {
      const labels: string[] = [];
      Reflect.set(globalThis, "timelineLabels", labels);
      // Canvas supplies the same instance when the wrapper calls the original method.
      // oxlint-disable-next-line typescript/unbound-method
      const drawText = CanvasRenderingContext2D.prototype.fillText;
      CanvasRenderingContext2D.prototype.fillText = function (text, x, y, maxWidth) {
        labels.push(text);
        drawText.call(this, text, x, y, maxWidth);
      };
    });
    const labels = async () =>
      z
        .array(z.string())
        .parse(await page.evaluate((): unknown => Reflect.get(globalThis, "timelineLabels")));

    await page.setViewportSize({ width: width + 16, height: 480 });
    await page.goto(`/tests/browser/choice-canvas.html?width=${width}`);
    await expect(page.locator("canvas")).toHaveAttribute("data-ready", "true");
    expect(await labels()).toEqual(
      expect.arrayContaining([
        "Serpentine Scourge Left",
        "Serpentine Scourge Right",
        "Raptor Knuckles Northeast",
        "Raptor Knuckles Northwest",
        "~15.1",
      ]),
    );

    await page.goto(`/tests/browser/choice-canvas.html?width=${width}&selected`);
    await expect(page.locator("canvas")).toHaveAttribute("data-ready", "true");
    const selected = await labels();
    const firstScourge = selected.indexOf("Serpentine Scourge Left");
    expect(firstScourge).toBeGreaterThanOrEqual(0);
    expect(selected[firstScourge + 1]).toBe("12.5");
    // Later R12S choices can contain the same names. Only the current choice is resolved.
    expect(selected).not.toContain("~12.5");
    expect(errors).toEqual([]);
  });
}
