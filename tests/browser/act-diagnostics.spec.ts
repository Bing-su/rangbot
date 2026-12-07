import { readFile } from "node:fs/promises";

import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { expect, test } from "@playwright/test";
import { z } from "zod";

test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    const capacity = 5_760_000;
    const diagnosticBuffer = new ArrayBuffer(capacity);
    const publishBuffer = (surface: string, buffer: ArrayBuffer) => {
      globalThis.dispatchEvent(
        Object.assign(new Event("sharedbufferreceived"), {
          additionalData: { kind: "overlayBuffer", surface, capacity },
          getBuffer: () => buffer,
        }),
      );
    };
    const observeDiagnosticFrame = (descriptor: string) => {
      const frame: unknown = JSON.parse(descriptor);
      if (
        frame instanceof Object &&
        "surface" in frame &&
        frame.surface === "diagnostic" &&
        "frameId" in frame &&
        "width" in frame &&
        "height" in frame
      ) {
        const pixels = new Uint8Array(
          diagnosticBuffer,
          0,
          Number(frame.width) * Number(frame.height) * 4,
        );
        if (pixels.some((value, index) => index % 4 === 3 && value !== 0)) {
          document.documentElement.dataset.diagnosticFrame = JSON.stringify(frame);
        }
      }
    };
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
          postMessage: (message: string) => {
            if (message === "rangbot:surfaces:connect") {
              for (const surface of ["timeline", "alerts", "diagnostic"]) {
                publishBuffer(
                  surface,
                  surface === "diagnostic" ? diagnosticBuffer : new ArrayBuffer(capacity),
                );
              }
              return;
            }
            if (message.startsWith("rangbot:surface:")) {
              observeDiagnosticFrame(message.slice("rangbot:surface:".length));
              return;
            }
            if (message.startsWith("rangbot:surface-preview:")) {
              globalThis.dispatchEvent(
                new MessageEvent("message", {
                  data: {
                    kind: "surfacePreviewStatus",
                    surface: message.slice("rangbot:surface-preview:".length),
                    ok: true,
                  },
                }),
              );
            }
            if (message.startsWith("rangbot:position:")) {
              const status = {
                kind: "positionStatus",
                surface: "timeline",
                enabled: message.endsWith(":on"),
              };
              globalThis.dispatchEvent(
                new MessageEvent("message", {
                  data: message.endsWith(":off")
                    ? { ...status, position: { left: 20, top: 30 } }
                    : status,
                }),
              );
            }
            if (!message.startsWith("rangbot:diagnostics:")) {
              return;
            }
            const [, , requestId] = message.split(":");
            const inputSource = globalThis.diagnosticInputSource;
            const lostSource = globalThis.diagnosticLostSource;
            const height = globalThis.diagnosticOverlayHeight;
            const width = globalThis.diagnosticOverlayWidth;
            globalThis.dispatchEvent(
              new MessageEvent("message", {
                data: {
                  actVersion: "3.8",
                  captureStarted: false,
                  captureStopped: false,
                  captureSaved: false,
                  captureStatus: "Idle",
                  gameSourceLost: lostSource ?? null,
                  packetProfileIssue: null,
                  packetAttachAttempts: 1,
                  packetAttachFailures: 0,
                  packetAttachLogId: null,
                  packetHeaderChecks: 0,
                  territoryResets: 0,
                  unsupportedFamilies: [],
                  packetInvalidFrames: 0,
                  gameBuild: null,
                  inputSource: inputSource ?? null,
                  kind: "hostDiagnostics",
                  overlayWidth: width ?? null,
                  overlayHeight: height ?? null,
                  overlayPositionVisible: null,
                  overlayFrameSequence: null,
                  overlayReady: height !== undefined,
                  packetCallbacks: 1,
                  packetFamilies: [
                    {
                      actualPayloadBytes: 18,
                      decodeRejected: 0,
                      decodeLogId: 7,
                      minimumPayloadBytes: 19,
                      group: "MapEffect",
                      family: "MapEffect4",
                      firstSequence: null,
                      lastMismatchBytes: 18,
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
      value: { writeText: (text: string) => (globalThis.diagnosticCopy = text) },
    });
  });
});

test("records combat decisions only on request and resets recording after reload", async ({
  page,
}) => {
  await page.clock.install({ time: new Date("2026-11-07T12:00:00Z") });
  await page.clock.pauseAt(new Date("2026-11-07T13:00:00Z"));
  await page.goto("/");
  const send = async (data: InputFixture) =>
    page.evaluate<boolean, unknown>(
      (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
      data,
    );
  const cast = async (sequence: number) =>
    send({
      kind: "log",
      sourceId: "decision-test",
      sequence,
      elapsedMs: sequence * 100,
      imported: false,
      line: "[12:00:00.000] StartsCasting 14:40000001:Honey B. Lovely:9164:Call Me Honey:E0000000::5.00:100:100:0:0",
    });
  await send({ kind: "inputStarted", sourceId: "decision-test" });
  await send({
    kind: "zoneSnapshot",
    sourceId: "decision-test",
    sequence: 1,
    elapsedMs: 0,
    zoneId: "4CB",
  });
  await cast(2);
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Plugin Log", exact: true }).click();
  const recording = page.getByRole("switch", { name: "Record combat decisions" });
  const decisions = page
    .getByRole("list", { name: "Recent diagnostics" })
    .getByText(/Combat decision recorded/);
  await expect(recording).not.toBeChecked();
  await expect(decisions).toHaveCount(0);
  await test.step("record only while enabled and retain stopped records", async () => {
    await recording.focus();
    await page.keyboard.press("Space");
    await expect(recording).toBeChecked();
    await cast(3);
    await expect(decisions).toHaveCount(1);
    await recording.click();
    await cast(4);
    await expect(decisions).toHaveCount(1);
    await page.getByRole("button", { name: "Copy filtered logs" }).click();
    const copied = await page.evaluate(() => String(globalThis.diagnosticCopy));
    expect(copied).toContain('"messageKey": "global.aoe"');
    expect(copied).not.toContain("Honey B. Lovely");
  });
  await test.step("do not persist recording across restarts", async () => {
    await recording.click();
    await page.reload();
    await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
    await page.getByRole("tab", { name: "Plugin Log", exact: true }).click();
    await expect(recording).not.toBeChecked();
  });
});

test("shows the recording control and explanation in Korean at narrow width", async ({ page }) => {
  await page.addInitScript(() => {
    localStorage.setItem(
      "rangbot.settings",
      'version = 12\nuiLanguage = "ko"\ncontentLanguage = "en"\nlogLanguage = "unknown"\nspeechEnabled = true\nsoundEnabled = true\noverlayAlerts = true\noverlayTimeline = true\noverlayScale = 100\noverlayStyle = "light"\ntimelineDensity = "comfortable"\n[triggerOptions]',
    );
  });
  await page.setViewportSize({ width: 640, height: 720 });
  await page.goto("/");
  await page.getByRole("tab", { name: "진단", exact: true }).click();
  await page.getByRole("tab", { name: "플러그인 로그", exact: true }).click();
  const recording = page.getByRole("switch", { name: "전투 판단 기록" });
  await expect(recording).not.toBeChecked();
  await expect(recording).toHaveAccessibleDescription(/최근 판단 100개/);
  await recording.click();
  await expect(recording).toBeChecked();
});

test("does not invent an unresolved layout for the MapEffectSingle capture group", async ({
  page,
}) => {
  await page.goto("/");
  await page.getByRole("tab", { exact: true, name: "Diagnostics" }).click();
  await page.getByRole("button", { name: "Run all" }).click();
  await page.getByRole("button", { name: "Copy result" }).click();
  const run = z
    .object({ results: z.array(z.object({ testId: z.string() })) })
    .parse(JSON.parse(await page.evaluate(() => String(globalThis.diagnosticCopy))));
  expect(run.results.map(({ testId }) => testId)).not.toContain("packets.decode.MapEffectSingle");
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
  const original = await test.step("Configures the window and opens Diagnostics", async () => {
    await page.goto("/");
    const windowWidth = page.getByRole("spinbutton", { name: "Window width" });
    await windowWidth.fill("640");
    await windowWidth.press("Tab");
    await page.getByRole("tab", { exact: true, name: "Diagnostics" }).click();
    await expect(page.getByRole("tablist", { name: "Diagnostics" })).toHaveCSS(
      "flex-direction",
      "row",
    );
    return page.evaluate(() => localStorage.getItem("rangbot.settings"));
  });
  await page.getByRole("button", { name: "Run all" }).click();
  const rows = page.getByRole("region", { name: "Full Test" });
  await expect(rows.getByRole("button", { name: "Copy result" })).toBeEnabled();
  await rows.getByRole("button", { name: "Copy result" }).click();
  const copied = await page.evaluate(() => String(globalThis.diagnosticCopy)),
    run: unknown = JSON.parse(copied);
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
  await test.step("Acknowledges a diagnostic frame at the configured width", async () => {
    await overlay.getByText("Details", { exact: true }).click();
    // Finish expansion before scrolling to Confirm, so it cannot move between pointer down and up.
    await overlay
      .locator('[data-slot="accordion-content"][data-state="open"]')
      .evaluate(async (element) => {
        await Promise.all(element.getAnimations().map(async (animation) => animation.finished));
      });
    await overlay.getByRole("button", { name: "Preview" }).click();
    await expect(page.locator("html")).toHaveAttribute(
      "data-diagnostic-frame",
      /"surface":"diagnostic"/u,
    );
    const frame = z
      .object({ frameId: z.number().int(), width: z.number() })
      .parse(JSON.parse((await page.locator("html").getAttribute("data-diagnostic-frame")) ?? ""));
    await rows.getByRole("button", { name: "Copy result" }).click();
    expect(await page.evaluate(() => String(globalThis.diagnosticCopy))).not.toContain(
      "NATIVE_PREVIEW_SHOWN",
    );
    expect(frame.width).toBe(640);
    await page.evaluate(
      (frameId) =>
        globalThis.dispatchEvent(
          new MessageEvent("message", {
            data: {
              kind: "surfacePresented",
              surface: "diagnostic",
              frameId,
              ok: true,
              diagnostic: "displayed",
            },
          }),
        ),
      frame.frameId,
    );
    await expect
      .poll(async () => {
        await rows.getByRole("button", { name: "Copy result" }).click();
        return page.evaluate(() => String(globalThis.diagnosticCopy));
      })
      .toContain("NATIVE_PREVIEW_SHOWN");
  });
  await test.step("Confirms the preview and opens a correlated log", async () => {
    const beforeConfirmation = await page.evaluate(() => Date.now());
    await overlay.getByRole("button", { name: "Confirm" }).click();
    const confirmed = overlay.locator("li").filter({ hasText: "USER_CONFIRMED" });
    await confirmed.getByText("Technical details", { exact: true }).click();
    await expect(overlay.getByText("USER_CONFIRMED", { exact: true })).toBeVisible();

    await rows.getByRole("button", { name: "Copy result" }).click();
    const updated = z
      .object({ results: z.array(z.object({ code: z.string(), recordedAt: z.string() })) })
      .parse(JSON.parse(await page.evaluate(() => String(globalThis.diagnosticCopy))));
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
  await test.step("copies only the correlated test result", async () => {
    await page.getByRole("button", { name: "Copy filtered logs" }).click();
    const copiedLog = await page.evaluate(() => String(globalThis.diagnosticCopy));
    expect(copiedLog).toContain("overlay.window");
    expect(copiedLog).not.toContain("overlay.timeline");
  });
  await page.getByRole("tab", { name: "Full Test" }).click();
  await rows.getByRole("button", { name: "Rerun · Settings" }).click();
  await expect(rows.getByRole("button", { name: "Copy result" })).toBeEnabled();
  await expect(overlay.getByText("Details", { exact: true })).toBeVisible();
  await test.step("A transport gap is not a game reconnect", async () => {
    await page.evaluate(() => {
      const sourceId = "act-a";
      globalThis.diagnosticInputSource = sourceId;
      globalThis.diagnosticLostSource = sourceId;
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
      globalThis.diagnosticInputSource = sourceId;
      globalThis.diagnosticLostSource = "act-a";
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
    const report = await page.evaluate(() => String(globalThis.diagnosticCopy));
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

for (const { scale, actualHeight, status } of [
  { scale: 100, actualHeight: 520, status: "passed" },
  { scale: 150, actualHeight: 520, status: "passed" },
  { scale: 150, actualHeight: 500, status: "failed" },
]) {
  test(`compares configured physical bounds at scale ${scale} with native height ${actualHeight}`, async ({
    page,
  }) => {
    await page.addInitScript(
      (configuration) => {
        globalThis.diagnosticOverlayWidth = 640;
        globalThis.diagnosticOverlayHeight = configuration.actualHeight;
        localStorage.setItem(
          "rangbot.settings",
          `version = 12
uiLanguage = "en"
contentLanguage = "en"
logLanguage = "en"
speechEnabled = false
soundEnabled = false
overlayTimeline = true
overlayAlerts = true
overlayScale = ${configuration.scale}
overlayStyle = "dark"
timelineDensity = "compact"
[triggerOptions]
[surfaceSizes.timeline]
width = 640
height = 520
[surfaceSizes.alerts]
width = 560
height = 440`,
        );
      },
      { scale, actualHeight },
    );
    await page.goto("/");
    await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
    await page.getByRole("button", { name: "Run all" }).click();
    const rows = page.getByRole("region", { name: "Full Test" });
    await expect(rows.getByRole("button", { name: "Copy result" })).toBeEnabled();
    await rows.getByRole("button", { name: "Copy result" }).click();
    const report: unknown = JSON.parse(
      await page.evaluate(() => String(globalThis.diagnosticCopy)),
    );
    expect(report).toMatchObject({
      results: expect.arrayContaining([
        expect.objectContaining({
          testId: "overlay.scale",
          status,
          expected: { width: 640, height: 520 },
          actual: { width: 640, height: actualHeight },
        }),
        expect.objectContaining({
          testId: "overlay.canvas",
          status: "passed",
          expected: { width: 640, height: 520 },
          actual: { width: 640, height: 520 },
        }),
      ]),
    });
  });
}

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
    await page.getByRole("button", { name: "Show in game", exact: true }).click();
    await page.getByRole("button", { name: "I see the overlay" }).click();
    await page.reload();
    await counts();
    await expect(page.getByText("Move and lock the overlay.")).toBeVisible();
    await page.getByRole("button", { name: "Move / resize overlay" }).click();
    await page.getByRole("button", { name: "Cancel", exact: true }).click();
    await expect(page.getByRole("button", { name: "Move / resize overlay" })).toBeVisible();
    expect(await page.evaluate(() => localStorage.getItem("rangbot.settings"))).toBeNull();
    await page.getByRole("button", { name: "Move / resize overlay" }).click();
    await page.getByRole("button", { name: "Finish positioning" }).click();
  });

  await test.step("finishes setup with enabled audio and keeps setup completed", async () => {
    await expect(page.getByRole("tab", { name: "Audio" })).toHaveAttribute("aria-selected", "true");
    const audio = page.getByRole("tabpanel", { name: "Audio" });
    await expect(audio.getByRole("switch", { name: "Speech" })).toBeChecked();
    await expect(audio.getByRole("switch", { name: "Sound effects" })).toBeChecked();
    await expect(audio.getByRole("button", { name: /Play (speech|sound)/ })).toHaveCount(0);
    await expect(audio.getByText(/^Requests /)).toHaveCount(0);
    await audio.getByRole("button", { name: "Finish setup" }).click();
    await page.reload();
    await counts();
    await expect(page.getByRole("button", { name: "I see the overlay" })).toHaveCount(0);
    await expect(page.getByRole("switch", { name: "Timeline", exact: true })).toBeEnabled();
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
      .getByRole("tabpanel", { name: "Encounter" })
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
  await page.getByRole("button", { name: "Move / resize overlay" }).click();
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

test("exports raw replay inputs only on request and discards retained evidence", async ({
  page,
}, testInfo) => {
  await page.goto("/");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Replay recording", exact: true }).click();
  const save = page.getByRole("button", { name: "Save raw recording" });
  await expect(save).toBeDisabled();
  await expect(save).toHaveAccessibleDescription(/not anonymized/);
  await page.getByRole("button", { name: "Record next connection" }).click();
  await test.step("use the language at connection start even after the recording panel is closed", async () => {
    await page.getByRole("tab", { name: "Encounter", exact: true }).click();
    await page.getByRole("tab", { name: "Language", exact: true }).click();
    await page.getByRole("combobox", { name: "Encounter language", exact: true }).click();
    await page.getByRole("option", { name: "한국어", exact: true }).click();
    await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
    await page.getByRole("tab", { name: "Replay recording", exact: true }).click();
  });
  await page.evaluate(() => {
    for (const data of [
      { kind: "inputStarted", sourceId: "replay-browser" },
      { kind: "tick", sourceId: "replay-browser", sequence: 1, elapsedMs: 0 },
      {
        kind: "log",
        sourceId: "replay-browser",
        sequence: 2,
        elapsedMs: 10,
        imported: false,
        line: "[12:00:00.000] StartsCasting 14:40000001:새 보스:9164:새 번역:10000001:Private Player:5.00:100:100:0:0",
      },
    ]) {
      globalThis.dispatchEvent(new MessageEvent("message", { data }));
    }
  });
  await expect(page.getByText("Recording inputs.", { exact: false })).toBeVisible();
  await expect(page.getByText(/[0-9,]+ B$/)).toBeVisible();
  await test.step("download contains the observed source and input", async () => {
    const downloaded = page.waitForEvent("download");
    await save.click();
    const download = await downloaded;
    const file = testInfo.outputPath("replay.json");
    await download.saveAs(file);
    const recording = z
      .object({
        revision: z.string(),
        sourceId: z.string(),
        contentLanguage: z.string(),
        inputs: z.array(
          z.object({ kind: z.string(), sequence: z.number(), line: z.string().optional() }),
        ),
      })
      .parse(JSON.parse(await readFile(file, "utf8")));
    expect(recording).toEqual({
      revision: expect.stringMatching(/^source-sha256:[0-9a-f]{64}$/),
      sourceId: "replay-browser",
      contentLanguage: "ko",
      inputs: [
        { kind: "tick", sequence: 1 },
        {
          kind: "log",
          sequence: 2,
          line: "[12:00:00.000] StartsCasting 14:40000001:새 보스:9164:새 번역:10000001:Private Player:5.00:100:100:0:0",
        },
      ],
    });
  });
  await test.step("stop retains evidence, discard and reload clear it", async () => {
    await page.getByRole("button", { name: "Stop / cancel waiting" }).click();
    await expect(save).toBeEnabled();

    await page.getByRole("button", { name: "Discard recording" }).click();
    await expect(save).toBeDisabled();
    await page.getByRole("button", { name: "Record next connection" }).click();
    await page.reload();
    await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
    await page.getByRole("tab", { name: "Replay recording", exact: true }).click();
    await expect(page.getByText("Recording is off.", { exact: true })).toBeVisible();
  });
});

test("explains raw replay privacy and waiting in Korean at narrow width", async ({ page }) => {
  await page.addInitScript(() =>
    localStorage.setItem(
      "rangbot.settings",
      'version = 12\nuiLanguage = "ko"\ncontentLanguage = "en"\nlogLanguage = "unknown"\nspeechEnabled = true\nsoundEnabled = true\noverlayAlerts = true\noverlayTimeline = true\noverlayScale = 100\noverlayStyle = "light"\ntimelineDensity = "comfortable"\n[triggerOptions]',
    ),
  );
  await page.setViewportSize({ width: 640, height: 720 });
  await page.goto("/");
  await page.getByRole("tab", { name: "진단", exact: true }).click();
  await page.getByRole("tab", { name: "리플레이 녹화", exact: true }).click();
  const arm = page.getByRole("button", { name: "다음 연결 녹화" });
  await arm.focus();
  await page.keyboard.press("Space");
  await expect(arm).toBeDisabled();
  await expect(page.getByText(/입력을 다시 연결하면 녹화가 시작됩니다/)).toBeVisible();
  await expect(page.getByRole("button", { name: "원본 녹화 저장" })).toHaveAccessibleDescription(
    /익명화되지 않은/,
  );
});

test(`closing the recording panel cancels raw export`, async ({ page }) => {
  await page.addInitScript(() => {
    const NativeWorker = globalThis.Worker;
    globalThis.Worker = class extends NativeWorker {
      public constructor(url: string | URL, options?: WorkerOptions) {
        super(url, options);
        // Hold the response indefinitely to exercise panel teardown during conversion.
        super.terminate();
      }
      public override terminate() {
        super.terminate();
        document.documentElement.dataset.exportTerminated = "true";
      }
    };
  });
  await page.goto("/");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Replay recording", exact: true }).click();
  await page.getByRole("button", { name: "Record next connection" }).click();
  await page.evaluate(() => {
    for (const data of [
      { kind: "inputStarted", sourceId: "pending-export" },
      { kind: "tick", sourceId: "pending-export", sequence: 1, elapsedMs: 0 },
    ]) {
      globalThis.dispatchEvent(new MessageEvent("message", { data }));
    }
  });
  await page.getByRole("button", { name: "Save raw recording", exact: true }).click();
  await expect(page.getByText("Preparing download…", { exact: true })).toBeVisible();
  await page.getByRole("tab", { name: "Full Test", exact: true }).click();
  await expect(page.locator("html")).toHaveAttribute("data-export-terminated", "true");
});
