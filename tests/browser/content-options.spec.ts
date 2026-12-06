import type { Page } from "@playwright/test";
import { expect, test } from "@playwright/test";

import { sourceUrl } from "./servers";
import { installSurfaceHost, sendInput } from "./surface-host";

const fixtureUrl = new URL("/tests/browser/content-options.html", sourceUrl).href;

async function selectR12s(page: Page, width: number) {
  if (width === 320) {
    await page.getByRole("button", { name: "Choose encounter", exact: true }).click();
  }
  const search = page.getByRole("textbox", { name: "Find an encounter" });
  const navigation = page.getByRole("navigation", { name: "Choose encounter" });
  const result = navigation.getByRole("button", { name: /Lindwurm/ });
  await search.fill(width === 320 ? "린드블룸" : "R12S");
  await expect(result.getByText("Dawntrail / Raids", { exact: true })).toBeVisible();
  if (width === 320) {
    await search.fill("헤비급 4층");
    await expect(result).toBeVisible();
  }
  await result.press("Enter");
  await expect(page.getByRole("heading", { name: /Lindwurm/ })).toBeFocused();
}

for (const width of [320, 1024]) {
  test(`persists content strategies offline without overflow at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 720 });
    await page.goto("/");
    await page.getByRole("tab", { name: "Encounter", exact: true }).click();
    await page.getByRole("tab", { name: "Combat", exact: true }).click();
    await selectR12s(page, width);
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
    await selectR12s(page, width);
    await expect(strategy).toHaveText("DN");
  });
}

test("renders unrelated options with distinct namespaces and non-none defaults", async ({
  page,
}) => {
  await page.setViewportSize({ width: 320, height: 720 });
  await page.goto(fixtureUrl);
  const first = page.getByRole("region", { name: "first", exact: true });
  const second = page.getByRole("region", { name: "second", exact: true });
  await expect(first.getByRole("combobox", { name: "Strategy", exact: true })).toHaveText("South");
  await first.getByRole("combobox", { name: "Strategy", exact: true }).click();
  await expect(page.getByRole("option", { name: "West", exact: true })).toBeDisabled();
  await page.getByRole("option", { name: "North", exact: true }).click();
  await page.getByRole("button", { name: "Choose encounter", exact: true }).click();
  await page.getByRole("textbox", { name: "Find an encounter" }).fill("second");
  await page
    .getByRole("navigation", { name: "Choose encounter" })
    .getByRole("button", { name: /^second/ })
    .click();
  await expect(second.getByRole("switch", { name: "Enable reminder", exact: true })).toBeChecked();
  await expect(second.getByRole("combobox", { name: "Strategy", exact: true })).toHaveText("South");
  await expect
    .poll(async () => page.evaluate(() => localStorage.getItem("rangbot.settings")))
    .toContain('"first.strategy" = "north"');
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320);
});

test("keeps a declared ungrouped group distinct from options with no group", async ({ page }) => {
  const errors: string[] = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto(fixtureUrl);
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
  await page.goto(fixtureUrl);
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
  await page.goto(fixtureUrl);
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

test("opens the current fight only when requested", async ({ page }) => {
  await installSurfaceHost(page);
  await page.setViewportSize({ width: 1024, height: 720 });
  await page.goto("/");
  await page.getByRole("tab", { name: "Combat", exact: true }).click();
  await page.getByRole("textbox", { name: "Find an encounter" }).fill("South Horn");
  await page
    .getByRole("navigation", { name: "Choose encounter" })
    .getByRole("button", { name: /South Horn/ })
    .click();
  const heading = page.getByRole("heading", { name: /South Horn/ });
  await expect(heading).toBeVisible();
  const sourceId = "current-fight";
  await sendInput(page, { kind: "inputStarted", sourceId });
  await sendInput(page, {
    kind: "zoneSnapshot",
    sourceId,
    sequence: 1,
    elapsedMs: 0,
    zoneId: "52F",
  });
  const current = page.getByRole("button", { name: "Open current encounter" });
  await expect(current).toBeVisible();
  await expect(heading).toBeVisible();
  await current.click();
  await expect(page.getByRole("heading", { name: /Lindwurm/ })).toBeFocused();
});
