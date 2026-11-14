import { expect, test } from "@playwright/test";

import { installSurfaceHost, sendInput, surfaceFrame } from "./surface-host";

test("renders Summerford candidates, concurrent colored alerts and an observed loop", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.addInitScript(() => {
    localStorage.setItem(
      "rangbot.settings",
      `version = 12
uiLanguage = "ko"
contentLanguage = "ko"
logLanguage = "ko"
speechEnabled = false
soundEnabled = false
overlayTimeline = true
overlayAlerts = true
overlayScale = 100
overlayStyle = "dark"
timelineDensity = "compact"
[triggerOptions]`,
    );
  });
  await page.goto("/");
  const sourceId = "showcase",
    log = async (text: string, sequence: number, elapsedMs: number) =>
      sendInput(page, {
        kind: "log",
        sourceId,
        sequence,
        elapsedMs,
        imported: false,
        line: `[12:00:00.000] ChatLog 00:0038::${text}`,
      });
  await sendInput(page, { kind: "inputStarted", sourceId });
  await sendInput(page, {
    kind: "log",
    sourceId,
    sequence: 1,
    elapsedMs: 0,
    imported: false,
    line: "[12:00:00.000] Territory 01:86:Middle La Noscea",
  });
  await log("여름여울 타임라인 시작", 2, 0);
  await expect.poll(async () => (await surfaceFrame(page, "timeline")).sequence).toBe(2);
  expect((await surfaceFrame(page, "timeline")).height).toBeGreaterThan(400);
  await page.locator("#native-timeline").evaluate((canvas) => {
    canvas.removeAttribute("hidden");
    canvas.setAttribute("style", "background:#2b3540");
  });
  await page.locator("#native-timeline").screenshot({ path: "artifacts/overlay-timeline.png" });
  await log("여름여울 오버레이", 3, 100);
  await expect.poll(async () => (await surfaceFrame(page, "alerts")).sequence).toBe(3);
  const colors = await page.locator("#native-alerts").evaluate((canvas) => {
    if (!(canvas instanceof HTMLCanvasElement)) {
      throw new Error("Missing canvas");
    }
    const pixels = canvas.getContext("2d")?.getImageData(0, 0, canvas.width, canvas.height).data;
    if (pixels === undefined) {
      throw new Error("Missing pixels");
    }
    const found = new Set<string>();
    for (let index = 0; index < pixels.length; index += 4) {
      found.add(`${pixels[index]},${pixels[index + 1]},${pixels[index + 2]}`);
    }
    return ["241,245,249", "255,224,138", "255,150,146"].map((color) => found.has(color));
  });
  expect(colors).toEqual([true, true, true]);
  await page.locator("#native-alerts").evaluate((canvas) => {
    canvas.removeAttribute("hidden");
    canvas.setAttribute("style", "background:#2b3540");
  });
  await page.locator("#native-alerts").screenshot({ path: "artifacts/overlay-alerts.png" });
  await test.step("observes the selected route, merge and next loop iteration", async () => {
    await log("여름여울 왼쪽", 4, 4200);
    await log("여름여울 합류", 5, 6200);
    await log("여름여울 반복", 6, 9200);
    await sendInput(page, { kind: "tick", sourceId, sequence: 7, elapsedMs: 11300 });
    await expect.poll(async () => (await surfaceFrame(page, "timeline")).sequence).toBe(7);
    await page.locator("#native-timeline").screenshot({ path: "artifacts/overlay-loop.png" });
  });
});
