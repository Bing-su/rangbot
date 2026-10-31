/* oxlint-disable no-magic-numbers -- The full test path uses explicit synthetic inputs. */
import { expect, test } from "@playwright/test";

// Exercise the complete host, timeline, and alert sequence in one session.
// oxlint-disable-next-line max-statements
test("drives the test timeline and delayed alert from echo records", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "overlayMessages", messages);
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
  await page.goto("/?test=1");
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "overlayMessages"))))
    .toContain('"text":"testNetRegexTimeline"');
  const sourceId = "test-host",
    timestamp = "2026-10-30T12:00:00.0000000+09:00",
    checksum = "0123456789abcdef",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    log = (text: string) => `00|${timestamp}|0038||${text}|${checksum}`;
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    kind: "zoneSnapshot",
    sequence: 1,
    sourceId,
    zoneId: "86",
  });
  await send({
    elapsedMs: 10,
    imported: false,
    kind: "log",
    line: "[23:52:34.000] ChatLog 00:0038::testNetRegexTimeline",
    sequence: 2,
    sourceId,
  });
  await expect(
    page.getByRole("list", { name: "Live timeline" }).getByText("Angry Dummy", { exact: true }),
  ).toBeVisible();
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toContain('"sequence":2');
  await send({
    elapsedMs: 20,
    imported: false,
    kind: "log",
    line: log("cactbot test trigger countdown"),
    sequence: 3,
    sourceId,
  });
  await send({ elapsedMs: 2020, kind: "tick", sequence: 4, sourceId });
  await expect(page.getByText("Trigger countdown test", { exact: true })).toBeVisible();
  await send({ elapsedMs: 4010, kind: "tick", sequence: 5, sourceId });
  await expect(page.getByText("Stack for Angry Dummy", { exact: true })).toBeVisible();
  await send({
    elapsedMs: 4020,
    imported: false,
    kind: "log",
    line: log("cactbot test response"),
    sequence: 6,
    sourceId,
  });
  // Evaluate the live region only after the synthetic response arrives.
  // oxlint-disable-next-line one-var
  const live = page.locator("section[aria-labelledby='live-title']");
  await expect(live.getByText("1", { exact: true })).toBeVisible();
  await expect(live.getByText("2", { exact: true })).toBeVisible();
  await expect(live.getByText("3", { exact: true })).toBeVisible();
  await expect(live.getByText("Alarm:", { exact: true })).toHaveClass(/sr-only/);
  await expect(live.getByText("Alert:", { exact: true })).toHaveClass(/sr-only/);
  await expect(live.getByText("Info:", { exact: true }).first()).toHaveClass(/sr-only/);
  await page.getByRole("button", { name: "Timeline" }).click();
  await expect(page.getByRole("list", { name: "Live timeline" })).toBeVisible();
  await page.getByRole("button", { name: "Alerts" }).click();
  await expect(live.getByText("1", { exact: true })).toBeVisible();
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toContain('"image":null');
  await page.getByRole("button", { name: "Timeline" }).click();
  await page.getByRole("button", { name: "Alerts" }).click();
  await send({
    elapsedMs: 4030,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:001D::You bid farewell to the striking dummy.",
    sequence: 7,
    sourceId,
  });
  await expect(live.getByText("1", { exact: true })).not.toBeVisible();
  await expect(live.getByText("2", { exact: true })).not.toBeVisible();
  await expect(page.getByRole("list", { name: "Live timeline" })).not.toBeVisible();
  await send({
    elapsedMs: 4040,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:001D::You poke the striking dummy.",
    sequence: 8,
    sourceId,
  });
  await expect(live.getByText("poke #1", { exact: true })).toBeVisible();
  await send({
    elapsedMs: 4050,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:001D::You poke the striking dummy.",
    sequence: 9,
    sourceId,
  });
  await expect(live.getByText("poke #2", { exact: true })).toBeVisible();
  await send({
    elapsedMs: 4051,
    imported: false,
    kind: "log",
    line: log("testNetRegexTimeline"),
    sequence: 10,
    sourceId,
  });
  await send({ elapsedMs: 14_051, kind: "tick", sequence: 11, sourceId });
  await expect(
    page
      .getByRole("list", { name: "Live timeline" })
      .getByText("Active: Long Castbar", { exact: true }),
  ).toBeVisible();
  await send({ elapsedMs: 24_052, kind: "tick", sequence: 12, sourceId });
  await expect(page.getByText("Active: Long Castbar", { exact: true })).not.toBeVisible();
  await send({
    elapsedMs: 24_053,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:0:1260:DEADBEEF",
    sequence: 13,
    sourceId,
  });
  await expect(page.getByText("Local role: healer", { exact: true })).toBeVisible();
  await expect(
    page
      .getByRole("list", { name: "Live timeline" })
      .getByText("Super Tankbuster", { exact: true }),
  ).toBeVisible();
  await send({ elapsedMs: 27_051, kind: "tick", sequence: 14, sourceId });
  await expect(live.getByText("Super Tankbuster", { exact: true })).toHaveCount(2);
  await send({
    elapsedMs: 27_052,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Test Player",
    sequence: 15,
    sourceId,
  });
  await expect(
    page
      .getByRole("list", { name: "Live timeline" })
      .getByText("Death To Test Player!!", { exact: true }),
  ).toBeVisible();
  await send({ elapsedMs: 27_053, kind: "sourceLost", sequence: 16, sourceId });
  await expect(page.getByText("Death To Test Player!!", { exact: true })).not.toBeVisible();
});

test("shows elapsed wait time after the delayed timeline task completes", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {},
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/?test=1");
  const sourceId = "delayed-test",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      );
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:86:Zone",
    sequence: 1,
    sourceId,
  });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::testNetRegexTimeline",
    sequence: 2,
    sourceId,
  });
  await send({ elapsedMs: 6000, kind: "tick", sequence: 3, sourceId });
  await send({ elapsedMs: 16_000, kind: "tick", sequence: 4, sourceId });
  await send({ elapsedMs: 19_000, kind: "tick", sequence: 5, sourceId });
  await expect(page.getByText("Elapsed ms: 3000", { exact: true })).toBeVisible();
});

test("does not record an alert skipped after its display lifetime", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {},
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/?test=1");
  const sourceId = "expired-test",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      );
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:86:Zone",
    sequence: 1,
    sourceId,
  });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot test trigger countdown",
    sequence: 2,
    sourceId,
  });
  await send({ elapsedMs: 10_000, kind: "tick", sequence: 3, sourceId });
  await expect(page.getByText("Trigger countdown test", { exact: true })).not.toBeVisible();
  await expect(page.getByText("No alerts yet.")).toBeVisible();
});
