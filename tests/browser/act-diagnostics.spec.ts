import { expect, test } from "@playwright/test";

test("runs isolated checks, preserves settings, and opens a failed check's log", async ({
  page,
}) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
          postMessage: (message: string) => {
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
      expect.objectContaining({ mode: "live", status: "passed", testId: "connection.webview" }),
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
    await overlay.getByRole("button", { name: "Confirm" }).click();
    await expect(overlay.getByText("USER_CONFIRMED", { exact: true })).toBeVisible();
    await overlay
      .getByRole("listitem")
      .filter({ hasText: "overlay.window" })
      .getByRole("button", { name: "Plugin Log" })
      .click();
    await expect(page.getByRole("tab", { name: "Plugin Log" })).toHaveAttribute(
      "aria-selected",
      "true",
    );
    await expect(
      page
        .getByRole("tabpanel", { name: "Plugin Log" })
        .getByText("NATIVE_WINDOW", { exact: true }),
    ).toBeVisible();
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
});
