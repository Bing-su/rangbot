/* oxlint-disable max-statements -- Exercise the real host-message, settings, diagnostics and overlay path in one trace. */
import { expect, test } from "@playwright/test";

test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "structuredMessages", messages);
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
});

test("renders structured host input, cancels delayed scope work, and localizes output", async ({
  page,
}) => {
  await page.goto("/tests/browser/structured-timeline.html");
  await expect(page.getByRole("heading", { exact: true, name: "cactbot3" })).toHaveCSS(
    "font-family",
    /Inter Variable/,
  );
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "structuredMessages"))))
    .toContain('"text":"start-structured"');
  const sourceId = "structured-browser",
    send = (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    echo = (sequence: number, elapsedMs: number, text: string) =>
      send({
        elapsedMs,
        imported: false,
        kind: "log",
        line: `[12:00:00.000] ChatLog 00:0038::${text}`,
        sequence,
        sourceId,
      }),
    tick = (sequence: number, elapsedMs: number) =>
      send({ elapsedMs, kind: "tick", sequence, sourceId }),
    rows = page.getByRole("list", { name: "Live timeline" });
  await send({ kind: "inputStarted", sourceId });
  await send({ elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId, zoneId: "123" });
  await echo(2, 0, "start-structured");
  await expect(rows.getByText("Opening attack", { exact: true })).toBeVisible();
  await tick(3, 1500);
  await expect(page.getByText("Opening soon", { exact: true })).toBeVisible();
  await echo(4, 3000, "left-structured");
  await expect(rows.getByText("Left attack", { exact: true })).toBeVisible();
  await echo(5, 6000, "merge-structured");
  await tick(6, 7500);
  await expect(page.getByText("Left soon", { exact: true })).toHaveCount(0);
  await echo(7, 8000, "cycle-structured");
  await tick(8, 10_000);
  await expect(page.getByText("Pulse soon", { exact: true })).toBeVisible();
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await expect(page.getByText("곧 파동", { exact: true })).toBeVisible();
  await echo(9, 10_000, "wipe-structured");
  await expect(rows.getByText("파동", { exact: true })).toHaveCount(0);
  await expect(page.getByText("곧 파동", { exact: true })).toHaveCount(0);
  await echo(10, 11_000, "start-structured");
  await tick(11, 16_000);
  await expect(
    page.getByText("Timeline evidence is incomplete; no choice was inferred.", { exact: false }),
  ).toBeVisible();
  await expect(page.getByText("Input processing failed.", { exact: false })).toHaveCount(0);
});

test("fails closed on ambiguous control and drops pending alerts and live rows", async ({
  page,
}) => {
  await page.goto("/tests/browser/structured-timeline.html?ambiguous=1");
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "structuredMessages"))))
    .toContain('"text":"start-structured"');
  const sourceId = "ambiguous-browser",
    send = (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    rows = page.getByRole("list", { name: "Live timeline" });
  await send({ kind: "inputStarted", sourceId });
  await send({ elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId, zoneId: "123" });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::start-structured",
    sequence: 2,
    sourceId,
  });
  await send({ elapsedMs: 1000, kind: "tick", sequence: 3, sourceId });
  await expect(rows.getByText("Opening attack", { exact: true })).toBeVisible();
  await send({
    elapsedMs: 1200,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] StartsCasting 14:40000001:Boss:AB:Cast:10000001:Player:1.0:0:0:0:0",
    sequence: 4,
    sourceId,
  });
  await expect(page.getByText("Input processing failed.", { exact: false })).toBeVisible();
  await send({ elapsedMs: 1500, kind: "tick", sequence: 5, sourceId });
  await expect(page.getByText("Opening soon", { exact: true })).toHaveCount(0);
  await expect(rows.getByText("Opening attack", { exact: true })).toHaveCount(0);
});
