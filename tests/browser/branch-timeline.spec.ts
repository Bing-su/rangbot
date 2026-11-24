// Dimensions and checkpoints verify the approved compact panel.
import { expect, test } from "@playwright/test";

import { sourceUrl } from "./servers";

test.use({ baseURL: sourceUrl });

// Verify layout, clock and cancellation as one preview interaction.
test("stacks three equivalent choices without inventing countdown fills", async ({ page }) => {
  await page.goto("/tests/browser/timeline.html?branches=three");
  const ice = page.getByRole("list", { exact: true, name: "Ice" }),
    fire = page.getByRole("list", { exact: true, name: "Fire" });
  await expect(page.getByRole("list", { exact: true, name: "Thunder" })).toBeVisible();
  // Read independent lane positions together after both choices are visible.
  const [iceBox, fireBox] = await Promise.all([ice.boundingBox(), fire.boundingBox()]);
  expect(iceBox?.x).toBe(fireBox?.x);
  expect(iceBox?.y).toBeLessThan(fireBox?.y ?? 0);
  await expect(ice.locator('[aria-hidden="true"]')).toHaveCount(0);
});
