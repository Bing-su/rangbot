import { type Page, expect, test } from "@playwright/test";

import { chooseSetting } from "./settings-controls";
import { installSurfaceHost, sendInput, surfaceFrame, surfaceMessages } from "./surface-host";

for (const { surface, target, defaultWidth } of [
  { surface: "Timeline", target: "timeline", defaultWidth: "380" },
  { surface: "Alerts", target: "alerts", defaultWidth: "560" },
]) {
  test(`commits ${surface} bounds only when positioning finishes`, async ({ page }) => {
    await installSurfaceHost(page);
    await page.goto("/");
    await page
      .getByRole("group", { name: "Overlay to position" })
      .getByRole("button", { name: surface, exact: true })
      .click();
    await sendInput(page, {
      kind: "positionStatus",
      surface: target,
      enabled: true,
      size: { width: 700, height: 500 },
    });
    const background = page.getByRole("spinbutton", { name: "Background opacity" });
    await background.fill("70");
    await background.press("Tab");
    await sendInput(page, {
      kind: "positionStatus",
      surface: target,
      enabled: false,
      size: { width: 700, height: 500 },
      position: { left: 120, top: 80 },
    });
    await page.reload();
    await page
      .getByRole("group", { name: "Overlay to position" })
      .getByRole("button", { name: surface, exact: true })
      .click();
    await expect(page.getByRole("spinbutton", { name: "Window width" })).toHaveValue("700");
    await expect(page.getByRole("spinbutton", { name: "Window height" })).toHaveValue("500");
    await expect(background).toHaveValue("70");
  });
  test(`does not commit temporary ${surface} bounds when another preference is saved`, async ({
    page,
  }) => {
    await installSurfaceHost(page);
    await page.goto("/");
    await sendInput(page, { kind: "spikeCounts", live: 0, imported: 0 });
    await page
      .getByRole("group", { name: "Overlay to position" })
      .getByRole("button", { name: surface, exact: true })
      .click();
    await sendInput(page, {
      kind: "positionStatus",
      surface: target,
      enabled: true,
      size: { width: 700, height: 500 },
    });
    const background = page.getByRole("spinbutton", { name: "Background opacity" }),
      width = page.getByRole("spinbutton", { name: "Window width" });
    await background.fill("70");
    await background.press("Tab");
    await page.getByRole("button", { name: "Cancel", exact: true }).click();
    await sendInput(page, {
      kind: "positionStatus",
      surface: target,
      enabled: false,
      size: { width: Number(defaultWidth), height: 440 },
    });
    await expect(width).toHaveValue(defaultWidth);
    await page.reload();
    await page
      .getByRole("group", { name: "Overlay to position" })
      .getByRole("button", { name: surface, exact: true })
      .click();
    await expect(width).toHaveValue(defaultWidth);
    await expect(background).toHaveValue("70");
  });
}

test("keeps the initial alert window position when only its width changes", async ({ page }) => {
  await installSurfaceHost(page);
  await page.goto("/");
  await sendInput(page, { kind: "spikeCounts", live: 0, imported: 0 });
  await page
    .getByRole("group", { name: "Overlay to position" })
    .getByRole("button", { name: "Alerts", exact: true })
    .click();
  const width = page.getByRole("spinbutton", { name: "Window width" });
  await width.fill("640");
  await width.press("Tab");
  await expect
    .poll(async () => surfaceMessages(page))
    .toContain("rangbot:position:alerts:set:430,30,640,440");
  await page.getByRole("button", { name: "Reset position and size" }).click();
  await expect
    .poll(async () => surfaceMessages(page))
    .toContain("rangbot:position:alerts:set:430,30,560,440");
  await expect(width).toHaveValue("560");
});

test("updates preview bounds immediately for numeric and native window resizing", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.goto("/");
  const preview = page.getByRole("img", { name: "Example timeline and alert" }).locator("canvas"),
    width = page.getByRole("spinbutton", { name: "Window width" }),
    height = page.getByRole("spinbutton", { name: "Window height" });
  await width.fill("640");
  await width.press("Tab");
  await expect(preview).toHaveAttribute("width", "640");
  await height.fill("520");
  await height.press("Tab");
  await expect(preview).toHaveAttribute("height", "520");
  await sendInput(page, {
    kind: "positionStatus",
    surface: "timeline",
    enabled: true,
    size: { width: 700, height: 600 },
  });
  await expect(preview).toHaveAttribute("width", "700");
  await expect(preview).toHaveAttribute("height", "600");
});

test("toggles visibility without requesting a sample and saves independent window sizes", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.goto("/");
  const selection = page.getByRole("group", { name: "Overlay to position" }),
    visibility = page.getByRole("switch", { name: "Timeline", exact: true });
  await visibility.click();
  await expect(page.getByRole("switch", { name: "Timeline", exact: true })).not.toBeChecked();
  expect(
    await page.evaluate(
      () =>
        globalThis.surfaceMessages?.some((message) =>
          message.startsWith("rangbot:surface-preview:"),
        ) ?? false,
    ),
  ).toBe(false);
  await page.getByLabel("Window width").fill("640");
  await page.getByLabel("Window height").fill("520");
  await page.getByLabel("Window height").press("Tab");
  await selection.getByRole("button", { name: "Alerts", exact: true }).click();
  await expect(page.getByLabel("Window width")).toHaveValue("560");
  await page.getByLabel("Window width").fill("700");
  await page.getByLabel("Window width").press("Tab");
  await page.reload();
  await expect(page.getByLabel("Window width")).toHaveValue("640");
  await expect(page.getByLabel("Window height")).toHaveValue("520");
  await selection.getByRole("button", { name: "Alerts", exact: true }).click();
  await expect(page.getByLabel("Window width")).toHaveValue("700");
});

test("runs and pauses Summerford without commands, then restores live presentation", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.goto("/");
  await page.getByRole("button", { name: "Training replay", exact: true }).click();
  const demo = page.getByRole("region", { name: "Training replay" });
  await expect(demo.getByText("00:00 / 00:30", { exact: true })).toBeVisible();
  await demo.getByRole("button", { name: "Alert display" }).click();
  await expect.poll(async () => (await surfaceFrame(page, "timeline")).height).toBe(440);
  await demo.getByRole("button", { name: "Pause", exact: true }).click();
  const time = await demo.locator("span.tabular-nums").textContent();
  await expect.poll(async () => demo.locator("span.tabular-nums").textContent()).toBe(time);
  await expect(
    demo.getByRole("img", { name: "Timeline", exact: true }).locator("canvas"),
  ).toHaveAttribute("height", "440");

  await demo.getByRole("button", { name: "End preview" }).click();
  await expect(demo.getByRole("img")).toHaveCount(0);
});

async function observeDemoSpeech(page: Page) {
  await installSurfaceHost(page);
  await page.addInitScript(() => {
    let cancellations = 0,
      starts = 0;
    Reflect.set(globalThis, "SpeechSynthesisUtterance", EventTarget);
    Object.defineProperty(globalThis, "speechSynthesis", {
      configurable: true,
      value: {
        cancel: () => {
          cancellations += 1;
          globalThis.speechCancellations = cancellations;
        },
        speak: (utterance: EventTarget) => {
          starts += 1;
          globalThis.speechStarts = starts;
          utterance.dispatchEvent(new Event("start"));
        },
      },
    });
  });
  await page.goto("/");
  await page.getByRole("button", { name: "Training replay", exact: true }).click();
  return page.getByRole("region", { name: "Training replay" });
}

test("delivers a speech cue crossed between the last training tick and pause exactly once", async ({
  page,
}) => {
  await page.clock.install({ time: new Date("2026-01-01T00:00:00Z") });
  const demo = await observeDemoSpeech(page);
  const speech = demo.getByRole("button", { name: "Speech and sound" });
  await expect(speech).toBeEnabled();
  await page.clock.pauseAt(new Date("2026-01-01T00:01:00Z"));
  await speech.dispatchEvent("click");
  // Simulate a delayed timer. The pause handler is the first input past the 3 s cue.
  await demo.getByRole("button", { name: "Pause", exact: true }).evaluate((button) => {
    const read = performance.now.bind(performance);
    const pauseAt = performance.now() + 520;
    performance.now = () => pauseAt;
    try {
      button.dispatchEvent(new MouseEvent("click", { bubbles: true }));
    } finally {
      performance.now = read;
    }
  });
  await page.clock.runFor(600);
  expect(await page.evaluate(() => globalThis.speechStarts)).toBe(1);
  await demo.getByRole("button", { name: "Play", exact: true }).dispatchEvent("click");
  await page.clock.runFor(200);
  expect(await page.evaluate(() => globalThis.speechStarts)).toBe(1);
});

test("keeps demo speech independent of live reconnects and resets", async ({ page }) => {
  const demo = await observeDemoSpeech(page);
  await demo.getByRole("button", { name: "Speech and sound" }).click();
  await expect
    .poll(async () => page.evaluate(() => Number(globalThis.speechStarts)))
    .toBeGreaterThan(0);
  const before = await page.evaluate(() => Number(globalThis.speechCancellations));
  await sendInput(page, { kind: "inputStarted", sourceId: "live-during-demo" });
  await sendInput(page, {
    kind: "sourceLost",
    sourceId: "live-during-demo",
    sequence: 1,
    elapsedMs: 0,
  });
  expect(await page.evaluate(() => Number(globalThis.speechCancellations))).toBe(before);
});

test("completes and restarts training with localized status on a narrow screen", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.setViewportSize({ width: 390, height: 844 });
  await page.clock.install();
  await page.goto("/");
  await page.getByRole("tab", { name: "Content language", exact: true }).click();
  await chooseSetting(page, "Encounter language", "한국어");
  await page.getByRole("tab", { name: "App settings", exact: true }).click();
  await chooseSetting(page, "Interface language", "한국어");
  await page.getByRole("tab", { name: "인카운터", exact: true }).click();
  await page.getByRole("tab", { name: "오버레이", exact: true }).click();
  await page.getByRole("button", { name: "훈련 재생", exact: true }).click();
  const demo = page.getByRole("region", { name: "훈련 재생" });
  await test.step("complete and restart the training", async () => {
    await demo.getByRole("button", { name: "재생", exact: true }).click();
    await expect(demo.getByText("테스트 출력 중", { exact: true })).toBeVisible();
    await page.clock.fastForward(30_000);
    await expect(demo.getByText("재생 완료", { exact: true })).toBeVisible();
    await expect(demo.getByText("00:30 / 00:30", { exact: true })).toBeVisible();
    await expect(demo.getByRole("status").filter({ hasText: "재생 완료" })).not.toContainText(
      "00:30",
    );
    await demo.getByRole("button", { name: "재생", exact: true }).click();
    await expect(demo.getByText("재생 중", { exact: true })).toBeVisible();
    await demo.getByRole("button", { name: "일시정지", exact: true }).click();
  });
  await demo.scrollIntoViewIfNeeded();
  await expect
    .poll(async () => page.evaluate(() => document.documentElement.scrollWidth <= innerWidth))
    .toBe(true);

  await demo.getByRole("button", { name: "미리보기 종료", exact: true }).click();
  await expect(demo.getByText("테스트 출력 중", { exact: true })).toHaveCount(0);
});

const countPreviewRequests = async (page: Page) =>
  (await surfaceMessages(page)).filter((message) => message.startsWith("rangbot:surface-preview:"))
    .length;

for (const { leave, paused } of [
  { leave: "Audio", paused: false },
  { leave: "Diagnostics", paused: true },
]) {
  test(`returns native overlays to live output when training leaves for ${leave}`, async ({
    page,
  }) => {
    await installSurfaceHost(page);
    await page.clock.install();
    await page.goto("/");
    await page.getByRole("button", { name: "Training replay", exact: true }).click();
    const demo = page.getByRole("region", { name: "Training replay" });
    await test.step("replace the short sample with training", async () => {
      await sendInput(page, { kind: "spikeCounts", live: 1, imported: 0 });
      const sample = page.getByRole("button", { name: "Show in game" });
      await sample.click();
      await demo.getByRole("button", { name: "Full training", exact: true }).click();
      await expect(sample).toBeDisabled();
      await expect(page.getByRole("button", { name: "Move / resize overlay" })).toBeDisabled();
    });
    await expect(page.locator("#native-timeline")).toHaveAttribute("data-frame", /"preview":true/);
    if (paused) {
      await demo.getByRole("button", { name: "Pause", exact: true }).click();
    }

    const sourceId = "training-exit";
    await sendInput(page, { kind: "inputStarted", sourceId });
    await sendInput(page, {
      kind: "zoneSnapshot",
      sourceId,
      sequence: 1,
      elapsedMs: 0,
      zoneId: "86",
    });
    await sendInput(page, {
      kind: "log",
      sourceId,
      sequence: 2,
      elapsedMs: 100,
      imported: false,
      line: "[12:00:00.000] ChatLog 00:0038::rangbot start",
    });

    await page.getByRole("tab", { name: leave, exact: true }).click();
    await expect(demo).toHaveCount(0);
    await expect
      .poll(async () => surfaceFrame(page, "timeline"))
      .toMatchObject({ sourceId, sequence: 2, preview: false });
    const requests = await countPreviewRequests(page);
    await page.clock.fastForward(2500);
    expect(await countPreviewRequests(page)).toBe(requests);
    expect((await surfaceFrame(page, "timeline")).preview).toBe(false);
  });
}

test("persists basic and advanced timeline settings across reloads", async ({ page }) => {
  await page.goto("/");
  const advanced = page.getByRole("button", { name: "Advanced timeline settings" });
  const precision = page.getByRole("combobox", { name: "Countdown decimals" });
  await expect(precision).toBeHidden();
  await advanced.click();
  await chooseSetting(page, "Timeline frame rate (FPS)", "30");
  await chooseSetting(page, "Timeline motion", "Reduced motion");
  await chooseSetting(page, "Countdown decimals", "Always");
  await chooseSetting(page, "Progress bar range (s)", "20");
  const transitions = page.getByRole("switch", { name: "Show timeline transitions" });
  await transitions.click();
  await expect(transitions).not.toBeChecked();
  await page.reload();
  await advanced.click();
  await expect(page.getByRole("combobox", { name: "Timeline frame rate (FPS)" })).toHaveText("30");
  await expect(page.getByRole("combobox", { name: "Timeline motion" })).toHaveText(
    "Reduced motion",
  );
  await expect(precision).toHaveText("Always");
  await expect(page.getByRole("combobox", { name: "Progress bar range (s)" })).toHaveText("20");
  await expect(transitions).not.toBeChecked();
});

test("restores the last valid size and clears feedback when changing the target", async ({
  page,
}) => {
  await page.goto("/");
  const width = page.getByRole("spinbutton", { name: "Window width" });
  await width.fill("1");
  await width.press("Tab");
  await expect(width).toHaveValue("380");
  await expect(page.getByText(/Enter a width/)).toBeVisible();
  await page
    .getByRole("group", { name: "Overlay to position" })
    .getByRole("button", { name: "Alerts" })
    .click();
  await expect(width).toHaveValue("560");
  await expect(page.getByText(/Enter a width/)).toHaveCount(0);
});

test("releases the pending move when the window is unavailable", async ({ page }) => {
  await installSurfaceHost(page);
  await page.goto("/");
  await sendInput(page, { kind: "spikeCounts", live: 0, imported: 0 });
  const move = page.getByRole("button", { name: "Move / resize overlay" });
  await move.click();
  await expect(move).toBeDisabled();
  await sendInput(page, { kind: "positionStatus", surface: "timeline", enabled: false });
  await sendInput(page, { kind: "overlayStatus", ok: false });
  await expect(move).toBeEnabled();
});

for (const command of ["rangbot:surface-preview:alerts", "rangbot:surface-clear:timeline"]) {
  test(`reports a partial training host failure for ${command}`, async ({ page }) => {
    await installSurfaceHost(page, command);
    await page.goto("/");
    await page.getByRole("button", { name: "Training replay", exact: true }).click();
    const demo = page.getByRole("region", { name: "Training replay" });
    await demo.getByRole("button", { name: "Play", exact: true }).click();
    await demo.getByRole("button", { name: "End preview" }).click();
    await expect(demo.getByRole("alert")).toBeVisible();
    expect(await surfaceMessages(page)).toContain("rangbot:surface-clear:alerts");
  });
}

test("republishes a paused training frame when the host lease has expired", async ({ page }) => {
  await installSurfaceHost(page);
  await page.clock.install();
  await page.goto("/");
  await page.getByRole("button", { name: "Training replay", exact: true }).click();
  const demo = page.getByRole("region", { name: "Training replay" });
  await demo.getByRole("button", { name: "Full training", exact: true }).click();
  await demo.getByRole("button", { name: "Pause", exact: true }).click();
  await page.clock.runFor(300);
  const timeline = page.locator("canvas#native-timeline[data-frame]"),
    paused = await timeline.evaluate((canvas: HTMLCanvasElement) => {
      const pixels = canvas.toDataURL();
      canvas.getContext("2d")?.clearRect(0, 0, canvas.width, canvas.height);
      return {
        pixels,
        cleared: canvas.toDataURL(),
        offset: globalThis.surfaceMessages?.length ?? 0,
      };
    });
  expect(paused.pixels === paused.cleared).toBe(false);
  await page.clock.fastForward(5000);
  await page.clock.runFor(300);
  await expect
    .poll(async () =>
      timeline.evaluate(
        (canvas: HTMLCanvasElement, pixels) => canvas.toDataURL() === pixels,
        paused.pixels,
      ),
    )
    .toBe(true);
  const messages = (await surfaceMessages(page)).slice(paused.offset),
    renewal = messages.indexOf("rangbot:surface-preview:timeline"),
    frame = await timeline.getAttribute("data-frame");
  expect(renewal).toBeGreaterThanOrEqual(0);
  expect(messages.indexOf(`rangbot:surface:${frame}`)).toBeGreaterThan(renewal);
  await expect(demo.getByRole("button", { name: "Play", exact: true })).toBeEnabled();
});

test("locks geometry until the host confirms a cancellation requested before the move starts", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.goto("/");
  await sendInput(page, { kind: "spikeCounts", live: 0, imported: 0 });
  const width = page.getByRole("spinbutton", { name: "Window width" });
  await page.getByRole("button", { name: "Move / resize overlay" }).click();
  await page.getByRole("button", { name: "Cancel", exact: true }).click();
  expect(await surfaceMessages(page)).toContain("rangbot:position:cancel");
  await expect(width).toBeDisabled();
  await sendInput(page, {
    kind: "positionStatus",
    surface: "timeline",
    enabled: true,
    size: { width: 700, height: 440 },
  });
  await expect(page.getByRole("button", { name: "Finish positioning" })).toBeDisabled();
  await expect(width).toBeDisabled();
  await sendInput(page, {
    kind: "positionStatus",
    surface: "timeline",
    enabled: false,
    size: { width: 380, height: 440 },
  });
  await expect(width).toBeEnabled();
  await expect(width).toHaveValue("380");
});

test("attributes failed placement commands to the affected window", async ({ page }) => {
  await installSurfaceHost(page, "rangbot:position:set:30,30,380,440");
  await page.goto("/");
  await sendInput(page, { kind: "spikeCounts", live: 0, imported: 0 });
  await page.getByRole("button", { name: "Move / resize overlay" }).click();
  const warning = page.getByText(/The saved overlay position is unavailable/);
  await expect(warning).toContainText("Timeline");
  expect(await surfaceMessages(page)).not.toContain("rangbot:position:on");
  await sendInput(page, { kind: "overlayStatus", ok: true });
  await expect(warning).toBeVisible();
  await sendInput(page, { kind: "positionRestore", surface: "timeline", ok: true });
  await expect(warning).toHaveCount(0);
});
