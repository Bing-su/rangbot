/* oxlint-disable max-statements, one-var, no-await-in-loop -- Exercise the real registered encounter with synthetic ordered input. */
import { expect, test } from "@playwright/test";

test("shows E3N rows and concurrent translated targets at narrow width using keyboard controls", async ({
  page,
}, testInfo) => {
  await page.setViewportSize({ height: 740, width: 320 });
  await page.clock.install();
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => undefined,
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  const sourceId = "e3n-browser",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    time = "2026-11-02T12:00:00.000+09:00",
    name = "아주긴대상자이름".repeat(8),
    ability = [
      "21",
      time,
      "40000001",
      "Leviathan",
      "3FC4",
      "Tidal Roar",
      "10000001",
      "Player",
      ...Array<string>(36).fill("0"),
      "ABCD",
      "0",
      "2",
      "0123456789abcdef",
    ].join("|"),
    events = [
      { elapsedMs: 0, kind: "zoneSnapshot", zoneId: "353" },
      { elapsedMs: 12_500, imported: false, kind: "log", line: ability },
      {
        elapsedMs: 12_500,
        imported: false,
        kind: "log",
        line: `27|${time}|10000002|${name}|0000|0000|003E|0000|0000|0000|0123456789abcdef`,
      },
      {
        elapsedMs: 12_500,
        imported: false,
        kind: "log",
        line: `27|${time}|10000002|${name}|0000|0000|00AD|0000|0000|0000|0123456789abcdef`,
      },
    ];
  await send({ kind: "inputStarted", sourceId });
  for (const [index, event] of events.entries()) {
    await send({ ...event, sequence: index + 1, sourceId });
  }
  const timeline = page.getByRole("list", { name: "Live timeline" }),
    language = page
      .getByRole("group", { name: "Encounter language" })
      .getByRole("button", { name: "한국어" });
  await expect(timeline.getByRole("listitem").nth(1)).toBeVisible();
  await expect(page.getByText(`Stack on ${name}`, { exact: true })).toBeVisible();
  await expect(page.getByText(`Knockback on ${name}`, { exact: true })).toBeVisible();
  await language.focus();
  await page.keyboard.press("Space");
  await expect(language).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByText(`${name}에게 집합`, { exact: true })).toBeVisible();
  await expect(timeline.getByText("바다의 포효", { exact: true }).first()).toBeVisible();
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  await page.screenshot({ fullPage: true, path: testInfo.outputPath("e3n-narrow.png") });
  await send({ elapsedMs: 13_000, kind: "sourceLost", sequence: 5, sourceId });
  await expect(timeline).toHaveCount(0);
  await expect(page.getByText(`${name}에게 집합`, { exact: true })).toHaveCount(0);
});
