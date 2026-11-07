import { expect, test } from "@playwright/test";
import type { Locator } from "@playwright/test";

import { installSurfaceHost, sendInput } from "./surface-host";

const alpha = async (canvas: Locator) =>
  canvas.evaluate((element) => {
    if (!(element instanceof HTMLCanvasElement)) {
      throw new Error("Expected canvas");
    }
    const pixels = element.getContext("2d")?.getImageData(0, 0, element.width, element.height).data;
    if (pixels === undefined) {
      throw new Error("Expected rendered pixels");
    }
    let maximum = 0;
    for (let index = 3; index < pixels.length; index += 4) {
      maximum = Math.max(maximum, pixels[index] ?? 0);
    }
    return { corner: pixels[3], maximum };
  });

test("saves independent background/content opacity and supports keyboard sliders", async ({
  page,
}) => {
  await page.goto("/");
  const background = page.getByRole("spinbutton", { name: "Background opacity" }),
    content = page.getByRole("spinbutton", { name: "Content opacity" }),
    select = page.getByRole("group", { name: "Overlay to position" });
  await expect(background).toHaveValue("80");
  await expect(content).toHaveValue("100");
  await page.getByRole("slider", { name: "Background opacity" }).focus();
  await page.keyboard.press("ArrowLeft");
  await expect(background).toHaveValue("79");
  await content.fill("45");
  await content.press("Tab");
  await select.getByRole("button", { name: "Alerts", exact: true }).click();
  await expect(background).toHaveValue("80");
  await expect(content).toHaveValue("100");
  await page.reload();
  await expect(background).toHaveValue("79");
  await expect(content).toHaveValue("45");
});

test("fades the timeline's completed content layer independently of its background", async ({
  page,
}) => {
  await page.goto("/");
  const canvas = page.getByRole("img", { name: "Example timeline and alert" }).locator("canvas"),
    background = page.getByRole("spinbutton", { name: "Background opacity" }),
    content = page.getByRole("spinbutton", { name: "Content opacity" });
  await expect.poll(async () => alpha(canvas)).toEqual({ corner: 204, maximum: 255 });
  await background.fill("0");
  await background.press("Tab");
  await expect.poll(async () => alpha(canvas)).toEqual({ corner: 0, maximum: 255 });
  await content.fill("50");
  await content.press("Tab");
  await expect.poll(async () => alpha(canvas)).toEqual({ corner: 0, maximum: 128 });
  await content.fill("0");
  await content.press("Tab");
  await expect.poll(async () => alpha(canvas)).toEqual({ corner: 0, maximum: 0 });
  await background.fill("100");
  await background.press("Tab");
  await expect.poll(async () => alpha(canvas)).toEqual({ corner: 255, maximum: 255 });
});

test("applies alert opacity without inheriting timeline values", async ({ page }) => {
  await page.goto("/");
  await page
    .getByRole("group", { name: "Overlay to position" })
    .getByRole("button", { name: "Alerts", exact: true })
    .click();
  const canvas = page.getByRole("img", { name: "Example timeline and alert" }).locator("canvas"),
    background = page.getByRole("spinbutton", { name: "Background opacity" }),
    content = page.getByRole("spinbutton", { name: "Content opacity" });
  await background.fill("0");
  await background.press("Tab");
  await content.fill("50");
  await content.press("Tab");
  await expect.poll(async () => alpha(canvas)).toEqual({ corner: 0, maximum: 128 });
  await content.fill("0");
  await content.press("Tab");
  await expect.poll(async () => alpha(canvas)).toEqual({ corner: 0, maximum: 0 });
});

test("keeps positioning borders visible when both layers are hidden", async ({ page }) => {
  await installSurfaceHost(page);
  await page.goto("/");
  const background = page.getByRole("spinbutton", { name: "Background opacity" }),
    content = page.getByRole("spinbutton", { name: "Content opacity" });
  await background.fill("0");
  await background.press("Tab");
  await content.fill("0");
  await content.press("Tab");
  await sendInput(page, { kind: "positionStatus", enabled: true });
  await expect.poll(async () => (await alpha(page.locator("#native-timeline"))).maximum).toBe(255);
});
