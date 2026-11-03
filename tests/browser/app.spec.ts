import spikeCounts from "$project/tests/fixtures/spike-counts.json" with { type: "json" };
// The fixture has three visible timeline entries.
import { expect, test } from "@playwright/test";

test("opens the application", async ({ page }) => {
  await page.clock.install();
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "Rangbot" })).toBeVisible();
  await expect(page.getByRole("tab", { name: "Settings" })).toHaveAttribute(
    "aria-selected",
    "true",
  );
  await page.getByRole("tab", { name: "Settings" }).press("ArrowDown");
  await expect(page.getByText("Live encounter content is ready to route.")).toBeVisible();
});

test("shows multiple occurrences of the same mechanic", async ({ page }) => {
  await page.goto("/tests/browser/timeline.html");
  await expect(page.getByRole("list", { name: "Timeline" }).getByRole("listitem")).toHaveText([
    "Repeated attack 10",
    "Repeated attack 20",
  ]);
});

test("accepts valid experimental host counts and ignores invalid messages", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await expect(page.getByText("Experimental ACT host: no status received")).toBeVisible();
  await page.evaluate(
    (data) => globalThis.dispatchEvent(new MessageEvent("message", { data })),
    spikeCounts,
  );
  await expect(page.getByText("Packet profile active")).toBeVisible();
  await page.evaluate((data) => globalThis.dispatchEvent(new MessageEvent("message", { data })), {
    ...spikeCounts,
    packetProfile: "ProfileUnavailable",
  });
  await expect(
    page.getByText("Packet profile unavailable for the reported game build"),
  ).toBeVisible();
  await expect(
    page.getByText(
      "Candidate prefixes — network zone 1, network cast 2, parsed zone 0, parsed cast 0",
    ),
  ).toBeVisible();
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: { imported: 2, kind: "spikeCounts", live: -1 },
      }),
    ),
  );
  await expect(page.getByText("Experimental ACT host: 5 live, 2 imported lines")).toBeVisible();
});

test("requests positioning and reflects the host's lock state", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "positionMessages", messages);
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
  await page.goto("/");
  await page.evaluate(
    (data) => globalThis.dispatchEvent(new MessageEvent("message", { data })),
    spikeCounts,
  );
  await page.getByRole("button", { name: "Move overlay" }).click();
  await expect
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "positionMessages"))))
    .toContain("rangbot:position:on");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { enabled: true, kind: "positionStatus" } }),
    ),
  );
  await page.getByRole("button", { name: "Finish positioning" }).click();
  await expect
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "positionMessages"))))
    .toContain("rangbot:position:off");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { enabled: false, kind: "positionStatus" } }),
    ),
  );
  await expect(page.getByRole("button", { name: "Move overlay" })).toHaveAttribute(
    "aria-pressed",
    "false",
  );
});

// This integration scenario checks the ordering and failure boundary as a whole.
test("reports a connection request that receives no response", async ({ page }) => {
  await page.clock.install();
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {
            /* This fixture does not consume this callback. */
          },
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.clock.fastForward(4000);
  await expect(page.getByText("Input failed; reload to reconnect.")).toBeVisible();
  await page.getByRole("tab", { name: "Plugin Log" }).click();
  await expect(page.getByText("Input heartbeat timed out; session cleared.")).toBeVisible();
});

test("fails closed when the host heartbeat stops", async ({ page }) => {
  await page.clock.install();
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {
            /* This fixture does not consume this callback. */
          },
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "act-1" } }),
    ),
  );
  await expect(page.getByText("Connected; waiting for a new zone record.")).toBeVisible();
  await page.clock.fastForward(4000);
  await expect(page.getByText("Input failed; reload to reconnect.")).toBeVisible();
});

// Exercise the timeout and new-source handshake together.
