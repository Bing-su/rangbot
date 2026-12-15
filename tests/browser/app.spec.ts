import spikeCounts from "$project/tests/fixtures/spike-counts.json" with { type: "json" };
import type { InputFixture } from "$project/tests/helpers/input-fixture";
// The fixture has three visible timeline entries.
import { expect, test } from "@playwright/test";

import { sourceUrl } from "./servers";

test("starts on one bow and shows the repository job without a territory change", async ({
  page,
}) => {
  // Freeze before navigation so page loading cannot race the test runner's wall clock.
  await page.clock.install({ time: new Date("2026-11-07T12:00:00Z") });
  await page.clock.pauseAt(new Date("2026-11-07T13:00:00Z"));
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
          postMessage: () => undefined,
        },
      },
    });
  });
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "Rangbot", exact: true })).toBeVisible();
  const sourceId = "cold-start",
    send = async (data: InputFixture) =>
      page.evaluate<boolean, unknown>(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      );
  await send({ kind: "inputStarted", sourceId });
  await send({ kind: "zoneSnapshot", sourceId, sequence: 1, elapsedMs: 0, zoneId: "86" });
  await send({
    kind: "playerSnapshot",
    sourceId,
    sequence: 2,
    elapsedMs: 1,
    playerId: "10000001",
    playerName: "Player",
    job: 23,
  });
  await send({ kind: "tick", sourceId, sequence: 3, elapsedMs: 5000 });
  await send({
    kind: "log",
    imported: false,
    sourceId,
    sequence: 4,
    elapsedMs: 5001,
    line: "00|2026-11-07T12:00:00.000+09:00|001D||Player가 나무인형에게 공손하게 인사합니다.|0",
  });
  // The first mechanic must already be processed before optional diagnostic controls load.
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(
    page
      .getByRole("region", { name: "Live alerts" })
      .getByText("Gather at center", { exact: true }),
  ).toBeVisible();
  await send({
    kind: "log",
    imported: false,
    sourceId,
    sequence: 5,
    elapsedMs: 5002,
    line: "[12:00:00.000] ChatLog 00:0038::rangbot role",
  });
  await expect(page.getByText(/Job: Bard.*Role: DPS/i)).toBeVisible();
  await send({
    kind: "playerSnapshot",
    sourceId,
    sequence: 6,
    elapsedMs: 5003,
    playerId: "10000001",
    playerName: "Player",
    job: 24,
  });
  await send({
    kind: "log",
    imported: false,
    sourceId,
    sequence: 7,
    elapsedMs: 5004,
    line: "[12:00:00.000] ChatLog 00:0038::rangbot role",
  });
  await expect(page.getByText(/Job: White Mage.*Role: Healer/i)).toBeVisible();
  await expect(
    page
      .getByRole("region", { name: "Live alerts" })
      .getByText("Gather at center", { exact: true }),
  ).toBeVisible();
});

test("loads diagnostic controls only when their tab opens", async ({ page }) => {
  const diagnosticRequests: string[] = [];
  page.on("request", (request) => {
    if (request.url().includes("/lib/diagnostics/diagnostics-panel.svelte")) {
      diagnosticRequests.push(request.url());
    }
  });
  await page.goto(new URL("/", sourceUrl).href);
  await expect(page.getByRole("heading", { name: "Rangbot", exact: true })).toBeVisible();
  expect(diagnosticRequests).toHaveLength(0);
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByRole("tab", { name: "Full Test", exact: true })).toBeVisible();
  expect(diagnosticRequests).toHaveLength(1);
});

test("opens the application", async ({ page }) => {
  await page.clock.install();
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "Rangbot" })).toBeVisible();
  await expect(page.getByRole("tab", { name: "Encounter", exact: true })).toHaveAttribute(
    "aria-selected",
    "true",
  );
  await page.getByRole("tab", { name: "App settings", exact: true }).press("ArrowDown");
  await expect(page.getByText("Encounter data loaded.")).toBeVisible();
});

test("shows multiple occurrences of the same mechanic", async ({ page }) => {
  await page.goto(new URL("/tests/browser/timeline.html", sourceUrl).href);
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
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  const overlay = page.getByRole("tabpanel", { name: "Full Test", exact: true });
  await expect(
    page
      .getByRole("complementary")
      .getByText("Waiting for ACT. Check the plugin is enabled.", { exact: true })
      .first(),
  ).toBeVisible();
  await page.evaluate(
    (data) => globalThis.dispatchEvent(new MessageEvent("message", { data })),
    spikeCounts,
  );
  await expect(overlay.getByText("Input bridge unavailable")).toBeVisible();
  await expect(
    page.getByRole("button", { name: "Diagnostics · Input bridge unavailable" }),
  ).toBeVisible();
  await expect(overlay.getByText("Packet profile active")).toBeVisible();
  await page.evaluate((data) => globalThis.dispatchEvent(new MessageEvent("message", { data })), {
    ...spikeCounts,
    packetProfile: "ProfileUnavailable",
  });
  await expect(overlay.getByText("No packet profile")).toBeVisible();
  await expect(overlay.getByText("Zone / cast · Network 1/2 · Parsed 0/0")).toBeVisible();
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: { imported: 2, kind: "spikeCounts", live: -1 },
      }),
    ),
  );
  await expect(overlay.getByText("Live 5 · Imported 2")).toBeVisible();
});

test("requests positioning and reflects the host's lock state", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    globalThis.positionMessages = messages;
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
  await page.getByRole("button", { name: "Move / resize overlay" }).click();
  await expect
    .poll(async () => page.evaluate(() => String(globalThis.positionMessages)))
    .toContain("rangbot:position:on");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: { enabled: true, kind: "positionStatus", surface: "timeline" },
      }),
    ),
  );
  await page.getByRole("button", { name: "Finish positioning" }).click();
  await expect
    .poll(async () => page.evaluate(() => String(globalThis.positionMessages)))
    .toContain("rangbot:position:off");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: { enabled: false, kind: "positionStatus", surface: "timeline" },
      }),
    ),
  );
  await expect(page.getByRole("button", { name: "Move / resize overlay" })).toBeVisible();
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
  await expect(page.getByText("Live input stopped.")).toBeVisible();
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
  await expect(
    page.getByRole("complementary").getByText("Connecting to input", { exact: true }),
  ).toBeVisible();
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "act-1" } }),
    ),
  );
  await expect(page.getByText("Waiting for game input", { exact: true })).toBeVisible();
  await expect(page.getByText("Waiting for zone data.")).toBeVisible();
  await page.clock.fastForward(4000);
  await expect(page.getByText("Live input stopped.")).toBeVisible();
  await expect(page.getByText("Input disconnected", { exact: true })).toBeVisible();
});

// Exercise the timeout and new-source handshake together.
test("reconnects after source loss and ignores records from the lost source", async ({ page }) => {
  await page.clock.install();
  await page.addInitScript(() => {
    globalThis.inputStartRequests = 0;
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => {
            if (message.startsWith("rangbot:start:")) {
              const starts = Number(globalThis.inputStartRequests);
              globalThis.inputStartRequests = starts + 1;
            }
          },
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  const send = async (data: InputFixture) =>
      page.evaluate<boolean, unknown>(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    startRequests = async () => page.evaluate(() => Number(globalThis.inputStartRequests));
  await expect.poll(startRequests).toBe(1);
  const lateZone = {
    elapsedMs: 2,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:86:Middle La Noscea",
    sequence: 3,
    sourceId: "act-a",
  };
  await test.step("clear the lost source and let its heartbeat expire", async () => {
    await send({ kind: "inputStarted", sourceId: "act-a" });
    await send({
      elapsedMs: 0,
      kind: "zoneSnapshot",
      sequence: 1,
      sourceId: "act-a",
      zoneId: "86",
    });
    await expect(page.getByText("Waiting for an alert.")).toBeVisible();
    await send({ elapsedMs: 1, kind: "sourceLost", sequence: 2, sourceId: "act-a" });
    await expect(page.getByText("Live input stopped.")).toBeVisible();
    // A late log must leave the original heartbeat deadline in place.
    await page.clock.fastForward(2000);
    await send(lateZone);
    await expect(page.getByText("Live input stopped.")).toBeVisible();
    await page.clock.fastForward(2000);
    await expect(page.getByText("Live input stopped.")).toBeVisible();
  });

  await send(spikeCounts);
  await expect.poll(startRequests).toBe(2);
  await send({ kind: "inputStarted", sourceId: "act-b" });
  await send(lateZone);
  await expect(page.getByText("Waiting for zone data.")).toBeVisible();
  await send({ elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId: "act-b", zoneId: "86" });
  await expect(page.getByText("Waiting for an alert.")).toBeVisible();
  await test.step("retries a rejected record without restarting the tab", async () => {
    await send({
      elapsedMs: 1,
      kind: "log",
      imported: false,
      line: "20|broken",
      sequence: 2,
      sourceId: "act-b",
    });
    await expect(page.getByText("Live input stopped.")).toBeVisible();
    await page.clock.fastForward(4000);
    await send(spikeCounts);
    await expect.poll(startRequests).toBe(3);
    await expect(
      page.getByRole("button", { name: "Diagnostics · Connecting to input" }),
    ).toBeVisible();
    await expect(page.getByText("Live input stopped.")).toHaveCount(0);
    await send({ kind: "inputStarted", sourceId: "act-c" });
    await send({
      elapsedMs: 0,
      kind: "zoneSnapshot",
      sequence: 1,
      sourceId: "act-c",
      zoneId: "86",
    });
    await expect(page.getByText("Waiting for an alert.")).toBeVisible();
    await expect(page.getByText("Live input stopped.")).toHaveCount(0);
  });
});
