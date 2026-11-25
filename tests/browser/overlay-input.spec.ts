import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { expect, test } from "@playwright/test";

test("keeps a recoverable roster error visible once after later inputs", async ({ page }) => {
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
  await page.evaluate(() => {
    const sourceId = "invalid-roster",
      send = (data: Record<string, InputFixture>) =>
        globalThis.dispatchEvent(new MessageEvent("message", { data: { ...data, sourceId } }));
    send({ kind: "inputStarted" });
    send({ kind: "zoneSnapshot", zoneId: "86", sequence: 1, elapsedMs: 0 });
    send({
      kind: "overlayEvent",
      sequence: 2,
      elapsedMs: 1,
      imported: false,
      payload: '{"type":"PartyChanged","party":"invalid"}',
    });
    // A tick must not report the same issue again, and later evidence must not erase the recorded diagnostic.
    send({ kind: "tick", sequence: 3, elapsedMs: 2 });
    send({
      kind: "log",
      sequence: 4,
      elapsedMs: 3,
      imported: false,
      line: "[12:00:00.000] 261 105:Change:40000001:PosX:1",
    });
    send({ kind: "tick", sequence: 5, elapsedMs: 4 });
  });
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Live input stopped.")).not.toBeVisible();
  await page.getByRole("tab", { name: "Plugin Log" }).click();
  const log = page.getByRole("list", { name: "Recent diagnostics" });
  await expect(
    log.getByRole("listitem").filter({ hasText: "Input processing failed." }),
  ).toHaveCount(1);
});

test("reports an invalid overlay IPC envelope instead of silently ignoring it", async ({
  page,
}) => {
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
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.evaluate(() => {
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "invalid-overlay" } }),
    );
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: {
          elapsedMs: 0,
          imported: false,
          kind: "overlayEvent",
          payload: { gameVersion: "fixture", type: "GameVersion" },
          sequence: 1,
          sourceId: "invalid-overlay",
        },
      }),
    );
  });
  await expect(page.getByText("Live input stopped.")).toBeVisible();
});
