import { expect, test } from "@playwright/test";
import { z } from "zod";

test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
          postMessage: (message: string) => {
            if (message.startsWith("rangbot:position:")) {
              const enabled = message.endsWith(":on");
              globalThis.dispatchEvent(
                new MessageEvent("message", {
                  data: {
                    kind: "positionStatus",
                    enabled,
                    ...(message.endsWith(":off") ? { position: { left: 20, top: 30 } } : {}),
                  },
                }),
              );
            }
            if (!message.startsWith("rangbot:diagnostics:")) {
              return;
            }
            const [, , requestId, image] = message.split(":");
            const inputSource: unknown = Reflect.get(globalThis, "diagnosticInputSource");
            const lostSource: unknown = Reflect.get(globalThis, "diagnosticLostSource");
            globalThis.dispatchEvent(
              new MessageEvent("message", {
                data: {
                  actVersion: "3.8",
                  captureStarted: false,
                  captureStopped: false,
                  captureSaved: false,
                  captureStatus: "Idle",
                  gameSourceLost: typeof lostSource === "string" ? lostSource : null,
                  packetProfileIssue: null,
                  packetAttachAttempts: 1,
                  packetAttachFailures: 0,
                  packetAttachLogId: null,
                  packetHeaderChecks: 0,
                  territoryResets: 0,
                  unsupportedFamilies: [],
                  packetInvalidFrames: 0,
                  gameBuild: null,
                  inputSource: typeof inputSource === "string" ? inputSource : null,
                  kind: "hostDiagnostics",
                  overlayWidth: null,
                  overlayHeight: null,
                  overlayPositionVisible: null,
                  overlayFrameSequence: null,
                  preview: image === undefined ? null : "Displayed",
                  overlayReady: false,
                  packetCallbacks: 1,
                  packetFamilies: [
                    {
                      actualPayloadBytes: 23,
                      decodeRejected: 0,
                      decodeLogId: 7,
                      expectedPayloadBytes: 24,
                      group: "MapEffect",
                      family: "MapEffect4",
                      firstSequence: null,
                      lastMismatchBytes: 23,
                      lastSequence: null,
                      lengthMismatches: 1,
                      noOutput: 0,
                      opcode: 912,
                      produced: 0,
                      queueRejected: 0,
                      queued: 0,
                      received: 1,
                    },
                  ],
                  packetProfile: "WaitingForBuild",
                  packetSubscribed: true,
                  pluginVersion: "1.0",
                  processSubscribed: true,
                  region: null,
                  replayEvidence: null,
                  replayStatus: "Idle",
                  requestId,
                },
              }),
            );
          },
        },
      },
    });
    Object.defineProperty(navigator, "clipboard", {
      configurable: true,
      value: { writeText: (text: string) => Reflect.set(globalThis, "diagnosticCopy", text) },
    });
  });
});

test("sorts log sources by time and distinguishes filtered empty results", async ({ page }) => {
  await page.goto("/");
  await page.evaluate(() => {
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: {
          kind: "pluginLog",
          entries: [
            { id: 1, time: 1, level: "info", source: "connection", code: "OLD_HOST" },
            {
              id: 2,
              time: 8_000_000_000_000,
              level: "info",
              source: "connection",
              code: "PACKET_ATTACH_FAILED",
            },
          ],
        },
      }),
    );
  });
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("button", { name: "Run all" }).click();
  await test.step("jump to the first failed check", async () => {
    await page.getByRole("button", { name: /Failed: [1-9]/ }).click();
    await expect(page.locator("#check-packets")).toBeFocused();
  });
  await page.getByRole("tab", { name: "Plugin Log" }).click();
  const log = page.getByRole("list", { name: "Recent diagnostics" });
  await expect(log.getByRole("listitem").first()).toContainText("Packet connection failed");
  await expect(log.getByRole("listitem").last()).toContainText("OLD_HOST");
  await expect(log.getByRole("button", { name: /Packet decoding · MapEffect4/ })).toBeVisible();
  const connection = log.getByRole("button", { name: /Test · Passed · ACT connection/ });
  await connection.click();
  await expect(connection).toHaveAttribute("aria-expanded", "true");
  await expect(log.getByText(/connection\.webview/).last()).toBeVisible();
  await page.evaluate(() => {
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: {
          kind: "pluginLog",
          entries: [
            { id: 1, time: 1, level: "info", source: "connection", code: "OLD_HOST" },
            {
              id: 2,
              time: 8_000_000_000_000,
              level: "info",
              source: "connection",
              code: "PACKET_ATTACH_FAILED",
            },
            {
              id: 3,
              time: 8_100_000_000_000,
              level: "info",
              source: "connection",
              code: "LATEST_HOST",
            },
          ],
        },
      }),
    );
  });
  await expect(log.getByRole("listitem").first()).toContainText("LATEST_HOST");
  await expect(connection).toHaveAttribute("aria-expanded", "true");
  await test.step("clear an empty filter", async () => {
    await page.getByRole("combobox", { name: "Source" }).click();
    await page.getByRole("option", { name: "Engine" }).click();
    await page.getByRole("combobox", { name: "Level" }).click();
    await page.getByRole("option", { name: "Error", exact: true }).click();
    await expect(page.getByText("No matching events.")).toBeVisible();
    await page.getByRole("button", { name: "Clear filters" }).click();
    await expect(log.getByText("Packet connection failed")).toBeVisible();
  });
});

test("runs isolated checks, preserves settings, and opens a failed check's log", async ({
  page,
}) => {
  await page.goto("/");
  const original = await page.evaluate(() => localStorage.getItem("rangbot.settings"));
  await page.getByRole("tab", { exact: true, name: "Diagnostics" }).click();
  await expect(page.getByRole("tablist", { name: "Diagnostics" })).toHaveCSS(
    "flex-direction",
    "row",
  );
  await page.getByRole("button", { name: "Run all" }).click();
  const rows = page.getByRole("region", { name: "Full Test" });
  await expect(rows.getByRole("button", { name: "Copy result" })).toBeEnabled();
  await rows.getByRole("button", { name: "Copy result" }).click();
  const copied = await page.evaluate(() => String(Reflect.get(globalThis, "diagnosticCopy")));
  const run: unknown = JSON.parse(copied);
  expect(run).toMatchObject({
    environment: { actVersion: "3.8" },
    results: expect.arrayContaining([
      expect.objectContaining({
        mode: "live",
        status: "passed",
        testId: "connection.webview",
        recordedAt: expect.any(String),
      }),
      expect.objectContaining({ mode: "sample", status: "passed", testId: "overlay.timeline" }),
      expect.objectContaining({ mode: "sample", status: "passed", testId: "overlay.canvas" }),
      expect.objectContaining({ mode: "live", status: "failed", testId: "overlay.window" }),
      expect.objectContaining({ mode: "sample", status: "passed", testId: "settings.round-trip" }),
      expect.objectContaining({
        code: "PACKET_LENGTH_MISMATCH",
        logIds: expect.arrayContaining(["host:7"]),
        status: "failed",
        testId: "packets.decode.MapEffect4",
      }),
    ]),
    schemaVersion: 1,
  });
  expect(await page.evaluate(() => localStorage.getItem("rangbot.settings"))).toBe(original);
  const overlay = rows
    .getByRole("listitem")
    .filter({ has: page.getByRole("button", { name: "Rerun · Overlay" }) });
  await test.step("Preview, confirm, and open a correlated log", async () => {
    await overlay.getByText("Details", { exact: true }).click();
    await overlay.getByRole("button", { name: "Preview" }).click();
    const beforeConfirmation = await page.evaluate(() => Date.now());
    await overlay.getByRole("button", { name: "Confirm" }).click();
    await expect(overlay.getByText("USER_CONFIRMED", { exact: true })).toBeVisible();
    await rows.getByRole("button", { name: "Copy result" }).click();
    const updated = z
      .object({ results: z.array(z.object({ code: z.string(), recordedAt: z.string() })) })
      .parse(
        JSON.parse(await page.evaluate(() => String(Reflect.get(globalThis, "diagnosticCopy")))),
      );
    const confirmation = updated.results.find(
      (result: { code: string }) => result.code === "USER_CONFIRMED",
    );
    expect(confirmation).toBeDefined();
    expect(Date.parse(confirmation?.recordedAt ?? "")).toBeGreaterThanOrEqual(beforeConfirmation);
    await overlay
      .getByRole("listitem")
      .filter({ hasText: "overlay.window" })
      .getByRole("button", { name: "Plugin Log" })
      .click();
    await expect(page.getByRole("tab", { name: "Plugin Log" })).toHaveAttribute(
      "aria-selected",
      "true",
    );
    const log = page.getByRole("tabpanel", { name: "Plugin Log" });
    await log.getByRole("button", { name: /Test · Failed · Overlay window/ }).click();
    await expect(log.getByText(/NATIVE_WINDOW/).last()).toBeVisible();
  });
  await page.getByRole("tab", { name: "Full Test" }).click();
  await rows.getByRole("button", { name: "Rerun · Settings" }).click();
  await expect(rows.getByRole("button", { name: "Copy result" })).toBeEnabled();
  await expect(overlay.getByText("Details", { exact: true })).toBeVisible();
  await test.step("A transport gap is not a game reconnect", async () => {
    await page.evaluate(() => {
      const sourceId = "act-a";
      Reflect.set(globalThis, "diagnosticInputSource", sourceId);
      Reflect.set(globalThis, "diagnosticLostSource", sourceId);
      for (const data of [
        { kind: "inputStarted", sourceId },
        { elapsedMs: 0, kind: "tick", sequence: 1, sourceId },
        { elapsedMs: 1, kind: "tick", sequence: 3, sourceId },
        {
          elapsedMs: 2,
          kind: "overlayEvent",
          imported: false,
          sequence: 4,
          sourceId,
          payload: '{"type":"ChangeZone","zoneID":134,"zoneName":null}',
        },
      ]) {
        globalThis.dispatchEvent(new MessageEvent("message", { data }));
      }
    });
    await rows.getByRole("button", { name: "Rerun · Lifecycle" }).click();
    const lifecycle = rows
      .getByRole("listitem")
      .filter({ has: page.getByRole("button", { name: "Rerun · Lifecycle" }) });
    await lifecycle.getByText("Details", { exact: true }).click();
    await expect(
      lifecycle.getByRole("listitem").filter({ hasText: "lifecycle.reconnect" }),
    ).toContainText("Check manually");
  });
  await test.step("Exports correlated game loss and recovery evidence", async () => {
    await page.evaluate(() => {
      const sourceId = "act-b";
      const rawLine = "32|2026-11-03T12:00:00+09:00|0";
      Reflect.set(globalThis, "diagnosticInputSource", sourceId);
      Reflect.set(globalThis, "diagnosticLostSource", "act-a");
      for (const data of [
        { elapsedMs: 3, kind: "sourceLost", sequence: 5, sourceId: "act-a" },
        { kind: "inputStarted", sourceId },
        {
          elapsedMs: 1,
          kind: "overlayEvent",
          imported: false,
          sequence: 1,
          sourceId,
          payload: JSON.stringify({ type: "LogLine", line: rawLine.split("|"), rawLine }),
        },
      ]) {
        globalThis.dispatchEvent(new MessageEvent("message", { data }));
      }
    });
    const rerun = page.getByRole("button", { name: "Rerun · Lifecycle" }),
      lifecycle = rows.getByRole("listitem").filter({ has: rerun });
    await rerun.click();
    await expect(
      lifecycle.getByRole("listitem").filter({ hasText: "lifecycle.disconnect" }),
    ).toContainText("Passed");
    await expect(
      lifecycle.getByRole("listitem").filter({ hasText: "lifecycle.reconnect" }),
    ).toContainText("Check manually");
    await page.evaluate(() => {
      const rawLine = "01|2026-11-03T12:00:00+09:00|86|Middle La Noscea|0";
      const data = {
        elapsedMs: 2,
        kind: "overlayEvent",
        imported: false,
        sequence: 2,
        sourceId: "act-b",
        payload: JSON.stringify({ type: "LogLine", line: rawLine.split("|"), rawLine }),
      };
      globalThis.dispatchEvent(new MessageEvent("message", { data }));
    });
    await rerun.click();
    await expect(
      lifecycle.getByRole("listitem").filter({ hasText: "lifecycle.reconnect" }),
    ).toContainText("Passed");
    await rows.getByRole("button", { name: "Copy result" }).click();
    const report = await page.evaluate(() => String(Reflect.get(globalThis, "diagnosticCopy")));
    expect(JSON.parse(report)).toMatchObject({
      results: expect.arrayContaining([
        expect.objectContaining({
          actual: {
            browserClearedOnLoss: true,
            hostObservedGameLoss: true,
            lossSourceMatches: true,
          },
          status: "passed",
          testId: "lifecycle.disconnect",
        }),
        expect.objectContaining({
          actual: {
            receivedFromNewSource: true,
            activeSourceMatches: true,
            latestGameInputSequence: 2,
          },
          status: "passed",
          testId: "lifecycle.reconnect",
        }),
      ]),
    });
    expect(report).not.toContain("act-a");
    expect(report).not.toContain("act-b");
  });
});

test("resumes setup after reload and links input loss to diagnostics", async ({ page }) => {
  await page.addInitScript(() => {
    HTMLMediaElement.prototype.play = async () => Promise.resolve();
  });
  await page.goto("/");
  const counts = async () =>
    page.evaluate(() => {
      globalThis.dispatchEvent(
        new MessageEvent("message", {
          data: { kind: "spikeCounts", live: 0, imported: 0 },
        }),
      );
    });

  await test.step("checks a host sample and positions the overlay", async () => {
    await counts();
    await expect(page.getByText("Waiting for game input.")).toBeVisible();
    await page.getByRole("button", { name: "Preview", exact: true }).click();
    await page.getByRole("button", { name: "I see the overlay" }).click();
    await page.reload();
    await counts();
    await expect(page.getByText("Move and lock the overlay.")).toBeVisible();
    await page.getByRole("button", { name: "Move overlay" }).click();
    await page.getByRole("button", { name: "Cancel", exact: true }).click();
    await expect(page.getByRole("button", { name: "Move overlay" })).toBeVisible();
    expect(await page.evaluate(() => localStorage.getItem("rangbot.settings"))).toBeNull();
    await page.getByRole("button", { name: "Move overlay" }).click();
    await page.getByRole("button", { name: "Finish positioning" }).click();
  });

  await test.step("confirms enabled audio and keeps setup completed", async () => {
    await expect(page.getByRole("tab", { name: "Audio" })).toHaveAttribute("aria-selected", "true");
    await page.getByRole("switch", { name: "Speech" }).click();
    const confirm = page.getByRole("button", { name: "I heard the samples" });
    await expect(confirm).toBeDisabled();
    await page.getByRole("button", { name: "Play sound" }).click();
    await confirm.click();
    await page.reload();
    await counts();
    await expect(page.getByRole("button", { name: "I see the overlay" })).toHaveCount(0);
    await expect(page.getByRole("button", { name: "Preview", exact: true })).toBeEnabled();
  });

  await test.step("opens diagnostics from audio when input disconnects", async () => {
    await page.getByRole("tab", { name: "Audio" }).click();
    await page.evaluate(() => {
      globalThis.dispatchEvent(
        new MessageEvent("message", {
          data: { kind: "inputStarted", sourceId: "setup-source" },
        }),
      );
      globalThis.dispatchEvent(
        new MessageEvent("message", {
          data: { kind: "sourceLost", sourceId: "setup-source", sequence: 1, elapsedMs: 0 },
        }),
      );
    });
    await expect(page.getByText("Connection lost.")).toBeVisible();
    await page
      .getByRole("tabpanel", { name: "Settings" })
      .getByRole("button", { name: "Diagnostics", exact: true })
      .click();
    await expect(page.getByRole("button", { name: "Run all" })).toBeVisible();
  });
});

test("keeps positioning incomplete when the settings cannot be saved", async ({ page }) => {
  const invalid = "version = 99";
  await page.addInitScript((original) => {
    localStorage.setItem("rangbot.settings", original);
    localStorage.setItem("rangbot.act.setup", "position");
  }, invalid);
  await page.goto("/");
  await page.evaluate(() => {
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: { kind: "spikeCounts", live: 0, imported: 0 },
      }),
    );
  });
  await page.getByRole("button", { name: "Move overlay" }).click();
  await page.getByRole("button", { name: "Finish positioning" }).click();
  await expect(page.getByText("Move and lock the overlay.")).toBeVisible();
  await expect(page.getByRole("tab", { name: "Audio" })).toHaveAttribute("aria-selected", "false");
  expect(
    await page.evaluate(() => [
      localStorage.getItem("rangbot.settings"),
      localStorage.getItem("rangbot.act.setup"),
    ]),
  ).toEqual([invalid, "position"]);
});
