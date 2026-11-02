/* oxlint-disable max-statements -- Capture the same authored states at desktop and narrow widths. */
import { expect, test } from "@playwright/test";

test("keeps Korean branch labels and controls usable in a narrow viewport", async ({
  page,
}, testInfo) => {
  await page.setViewportSize({ height: 1080, width: 1920 });
  await page.goto("/");
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await page
    .getByRole("group", { name: "Interface language" })
    .getByRole("button", { name: "한국어" })
    .click();
  const panel = page.getByRole("list", { exact: true, name: "하이델린 분기 타임라인" }),
    controls = page.getByRole("group", { name: "타임라인 예시 상태" });
  await expect(panel.getByRole("list", { exact: true, name: "지고의 홀리" })).toBeVisible();
  await panel.screenshot({ path: testInfo.outputPath("korean-before.png") });
  await page.screenshot({ fullPage: true, path: testInfo.outputPath("desktop.png") });
  await controls.getByRole("button", { exact: true, name: "지고의 홀리" }).click();
  await expect(panel.getByText("3.0", { exact: true })).toBeVisible();
  expect(await panel.textContent()).not.toMatch(/\d(?:초|s)/);
  await panel.screenshot({ path: testInfo.outputPath("korean-after.png") });
  await page.setViewportSize({ height: 740, width: 360 });
  await controls.getByRole("button", { name: "선택 전" }).click();
  await expect(panel.getByRole("list", { exact: true, name: "맞무리해" })).toBeVisible();
  expect(await panel.evaluate((element) => element.clientWidth)).toBeLessThan(300);
  expect(await panel.evaluate((element) => element.clientHeight)).toBeLessThanOrEqual(320);
  await panel.screenshot({ path: testInfo.outputPath("narrow.png") });
});
