// Dimensions and checkpoints verify the approved compact panel.
import { expect, test } from "@playwright/test";

// Verify layout, clock and cancellation as one preview interaction.
// oxlint-disable-next-line max-statements
test("keeps a readable bounded panel and collapses both authored paths", async ({
  page,
}, testInfo) => {
  await page.clock.install({ time: new Date("2026-11-02T00:00:00Z") });
  await page.goto("/");
  await page.clock.pauseAt(new Date("2026-11-02T00:01:00Z"));
  const panel = page.getByRole("list", { exact: true, name: "Hydaelyn branching timeline" }),
    controls = page.getByRole("group", { name: "Timeline example state" });
  await expect(panel.getByRole("list", { exact: true, name: "Highest Holy" })).toBeVisible();
  await expect(panel.getByRole("img", { name: "After choice" })).toBeVisible();
  await expect(panel.getByRole("img", { name: "After merge" })).toBeVisible();
  expect(await panel.textContent()).not.toContain("After choice");
  expect(await panel.textContent()).not.toContain("After merge");
  expect(await panel.evaluate((element) => element.clientWidth)).toBe(340);
  expect(await panel.evaluate((element) => element.clientHeight)).toBeLessThanOrEqual(320);
  await panel.screenshot({ path: testInfo.outputPath("before.png") });
  await page.screenshot({ fullPage: true, path: testInfo.outputPath("page.png") });
  await controls.getByRole("button", { exact: true, name: "Highest Holy" }).click();
  await expect(panel.getByRole("list", { exact: true, name: "Highest Holy" })).toHaveCount(0);
  expect(await panel.evaluate((element) => element.clientWidth)).toBe(340);
  await expect(panel.getByRole("img", { name: "After choice" })).toHaveCount(0);
  await expect(panel.getByText("3.0", { exact: true })).toBeVisible();
  await panel.screenshot({ path: testInfo.outputPath("after.png") });
  await controls.getByRole("button", { exact: true, name: "Play" }).click();
  await page.clock.runFor(1000);
  await controls.getByRole("button", { exact: true, name: "Pause" }).click();
  await expect(panel.getByText("2.0", { exact: true })).toBeVisible();
  await controls.getByRole("button", { exact: true, name: "Merge" }).click();
  await expect(panel.getByText("8.3", { exact: true })).toBeVisible();
  await expect(panel.getByRole("img", { name: "After merge" })).toHaveCount(0);
});

test("stacks three equivalent choices without inventing countdown fills", async ({ page }) => {
  await page.goto("/tests/browser/timeline.html?branches=three");
  const ice = page.getByRole("list", { exact: true, name: "Ice" }),
    fire = page.getByRole("list", { exact: true, name: "Fire" });
  await expect(page.getByRole("list", { exact: true, name: "Thunder" })).toBeVisible();
  // Read independent lane positions together after both choices are visible.
  // oxlint-disable-next-line one-var
  const [iceBox, fireBox] = await Promise.all([ice.boundingBox(), fire.boundingBox()]);
  expect(iceBox?.x).toBe(fireBox?.x);
  expect(iceBox?.y).toBeLessThan(fireBox?.y ?? 0);
  await expect(ice.locator('[aria-hidden="true"]')).toHaveCount(0);
});
