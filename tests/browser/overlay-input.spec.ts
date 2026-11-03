import { expect, test } from "@playwright/test";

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
  await expect(page.getByText("Input failed; reload to reconnect.")).toBeVisible();
});
