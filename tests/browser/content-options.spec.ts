import { expect, test } from "@playwright/test";

for (const width of [320, 1024]) {
  test(`persists content strategies offline without overflow at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 720 });
    await page.goto("/");
    await page.getByRole("tab", { name: "Encounter", exact: true }).click();
    await page.getByRole("tab", { name: "Combat", exact: true }).click();
    const strategy = page.getByRole("combobox", { name: "Replication 2", exact: true });
    await expect(strategy).toHaveText("Basic guidance");
    await strategy.click();
    await expect(page.getByRole("option", { name: "Banana Codex", exact: true })).toBeEnabled();
    await page.getByRole("option", { name: "DN", exact: true }).click();
    await expect(strategy).toHaveText("DN");
    await expect
      .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
      .toContain('"dt-raid-r12s.replication2Strategy" = "dn"');
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(width);
    await page.reload();
    await page.getByRole("tab", { name: "Combat", exact: true }).click();
    await expect(strategy).toHaveText("DN");
  });
}

test("renders unrelated options with distinct namespaces and non-none defaults", async ({
  page,
}) => {
  await page.setViewportSize({ width: 320, height: 720 });
  await page.goto("/tests/browser/content-options.html");
  const first = page.getByRole("region", { name: "first", exact: true });
  const second = page.getByRole("region", { name: "second", exact: true });
  await expect(first.getByRole("combobox", { name: "Strategy", exact: true })).toHaveText("South");
  await expect(second.getByRole("switch", { name: "Enable reminder", exact: true })).toBeChecked();
  await first.getByRole("combobox", { name: "Strategy", exact: true }).click();
  await expect(page.getByRole("option", { name: "West", exact: true })).toBeDisabled();
  await page.getByRole("option", { name: "North", exact: true }).click();
  await expect(second.getByRole("combobox", { name: "Strategy", exact: true })).toHaveText("South");
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toContain('"first.strategy" = "north"');
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320);
});

test("keeps a declared ungrouped group distinct from options with no group", async ({ page }) => {
  const errors: string[] = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto("/tests/browser/content-options.html");
  const first = page.getByRole("region", { name: "first", exact: true });
  await expect(
    first
      .getByRole("group", { name: "first", exact: true })
      .getByRole("combobox", { name: "Strategy", exact: true }),
  ).toHaveText("South");
  await expect(first.getByRole("switch", { name: "Enable reminder", exact: true })).toBeChecked();
  expect(errors).toEqual([]);
});

test("retains the stored selection and reports a write failure", async ({ page }) => {
  await page.goto("/tests/browser/content-options.html");
  const strategy = page
    .getByRole("region", { name: "first", exact: true })
    .getByRole("combobox", { name: "Strategy", exact: true });
  await page.evaluate(() => {
    Storage.prototype.setItem = () => {
      throw new Error("Storage unavailable");
    };
  });
  await strategy.click();
  await page.getByRole("option", { name: "North", exact: true }).click();
  await expect(strategy).toHaveText("South");
  await expect(page.getByRole("alert")).toContainText("Settings could not be loaded or saved");
  await strategy.click();
  await expect(page.getByRole("option", { name: "South", exact: true })).toHaveAttribute(
    "aria-selected",
    "true",
  );
  await page.keyboard.press("Escape");
  const reminder = page
    .getByRole("region", { name: "first", exact: true })
    .getByRole("switch", { name: "Enable reminder", exact: true });
  await reminder.click();
  await expect(reminder).toBeChecked();
});

test("repairs an invalid saved choice without deleting unrelated data", async ({ page }) => {
  await page.addInitScript(() =>
    localStorage.setItem(
      "rangbot.settings",
      'version = 12\noverlayScale = 100\noverlayStyle = "light"\ntimelineDensity = "comfortable"\nuiLanguage = "en"\ncontentLanguage = "ko"\nlogLanguage = "unknown"\nspeechEnabled = true\nsoundEnabled = true\noverlayAlerts = true\noverlayTimeline = true\n[triggerOptions]\n"first.strategy" = "invalid"\n"other.keep" = "preserved"',
    ),
  );
  await page.goto("/tests/browser/content-options.html");
  const strategy = page
    .getByRole("region", { name: "first", exact: true })
    .getByRole("combobox", { name: "Strategy", exact: true });
  await expect(strategy).toHaveAttribute("aria-invalid", "true");
  await strategy.focus();
  await page.keyboard.press("Space");
  await page.getByRole("option", { name: "North", exact: true }).press("Enter");
  await expect(strategy).toHaveText("North");
  await expect(strategy).toHaveAttribute("aria-invalid", "false");
  expect(await page.evaluate(() => localStorage.getItem("rangbot.settings"))).toContain(
    '"other.keep" = "preserved"',
  );
});
