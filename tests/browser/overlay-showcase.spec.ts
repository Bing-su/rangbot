import { expect, test } from "@playwright/test";

import { chooseSetting } from "./settings-controls";
import { installSurfaceHost, sendInput, surfaceFrame } from "./surface-host";

test("measures timeline frames acknowledged by the host during training", async ({ page }) => {
  await installSurfaceHost(page);
  await page.clock.install();
  await page.goto("/");
  await sendInput(page, { kind: "spikeCounts", live: 0, imported: 0 });
  const training = page.getByRole("region", { name: "Training replay" });
  await training.getByRole("button", { name: "Play", exact: true }).click();
  const meter = page.getByRole("region", { name: "Timeline delivery" });
  await meter.getByRole("button", { name: "Measure timeline for 5 seconds" }).click();
  await page.clock.runFor(5250);
  await expect(meter.getByRole("status")).toContainText(/380 × 440 · [\d,]+ frames · [\d.]+ FPS/);
});

test("plays only the most urgent effect when one input emits several warnings", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.addInitScript(() => {
    HTMLMediaElement.prototype.play = async function () {
      const file = new URL(this.src).pathname.split("/").at(-1);
      document.body.dataset.playedCues = [document.body.dataset.playedCues, file]
        .filter(Boolean)
        .join(" ");
    };
  });
  await page.goto("/");
  await page.getByRole("tab", { name: "Audio", exact: true }).click();
  await chooseSetting(page, "Alert output", "Sound only");
  await page.getByRole("switch", { name: "Speech", exact: true }).click();

  const sourceId = "coincident-effects";
  await sendInput(page, { kind: "inputStarted", sourceId });
  await sendInput(page, {
    kind: "zoneSnapshot",
    sourceId,
    sequence: 1,
    elapsedMs: 0,
    zoneId: "86",
  });
  // The showcase emits info, alarm, then alert from a single log entry.
  await sendInput(page, {
    kind: "log",
    sourceId,
    sequence: 2,
    elapsedMs: 10,
    imported: false,
    line: "[12:00:00.010] ChatLog 00:0038::rangbot overlay",
  });
  await expect(page.locator("body")).toHaveAttribute("data-played-cues", /^alarm-[\w-]+\.webm$/);
});

test("draws all three training diagram examples in order", async ({ page }) => {
  await page.clock.install();
  await page.goto("/");
  const training = page.getByRole("region", { name: "Training replay" });
  await training.getByRole("button", { name: "Diagrams", exact: true }).click();
  const canvas = training.getByRole("img", { name: "Alerts", exact: true }).locator("canvas");
  const guidance = training.getByRole("status", { name: "Diagrams" });

  const colors = async () =>
    canvas.evaluate((element) => {
      if (!(element instanceof HTMLCanvasElement)) {
        throw new Error("Missing alert canvas");
      }
      const pixels = element
        .getContext("2d")
        ?.getImageData(0, 0, element.width, element.height).data;
      if (pixels === undefined) {
        throw new Error("Missing alert pixels");
      }
      let grid = 0;
      let danger = 0;
      let safe = 0;
      for (let index = 0; index < pixels.length; index += 4) {
        if (pixels[index] === 37 && pixels[index + 1] === 55 && pixels[index + 2] === 62) {
          grid += 1;
        }
        if (pixels[index] === 239 && pixels[index + 1] === 68 && pixels[index + 2] === 68) {
          danger += 1;
        }
        if (pixels[index] === 134 && pixels[index + 1] === 212 && pixels[index + 2] === 187) {
          safe += 1;
        }
      }
      return { grid, danger, safe };
    });
  await expect.poll(async () => (await colors()).grid).toBeGreaterThan(1000);
  await expect(guidance).toHaveText("Move to the northeast cell");
  await page.clock.fastForward(4000);
  await expect.poll(async () => (await colors()).grid).toBe(0);
  await expect.poll(async () => (await colors()).danger).toBeGreaterThan(100);
  await expect(guidance).toHaveText("Move south of the center");
  const sector = await colors();
  await page.clock.fastForward(4000);
  // The route uses a smaller danger marker and a larger safe area thanks to its arrow.
  await expect.poll(async () => (await colors()).danger).toBeLessThan(sector.danger);
  await expect.poll(async () => (await colors()).safe).toBeGreaterThan(sector.safe);
  await expect(guidance).toHaveText("Go around the center on the right to A");
});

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
  await log("여름여울 오버레이", 3, 100);
  await expect.poll(async () => (await surfaceFrame(page, "alerts")).sequence).toBe(3);
  const alertColors = async () =>
    page.locator("#native-alerts").evaluate((canvas) => {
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
      return ["241,245,249", "255,224,138", "255,150,146", "134,212,187"].map((color) =>
        found.has(color),
      );
    });
  await expect.poll(alertColors).toEqual([true, true, true, true]);
  await sendInput(page, {
    kind: "positionStatus",
    surface: "alerts",
    enabled: false,
    size: { width: 360, height: 120 },
  });
  await expect.poll(async () => (await surfaceFrame(page, "alerts")).height).toBe(120);
  // The two actionable alerts still fit after the diagram is removed.
  await expect.poll(async () => (await alertColors()).slice(1)).toEqual([true, true, false]);
  await test.step("observes the selected route, merge and next loop iteration", async () => {
    await log("여름여울 왼쪽", 4, 4200);
    await log("여름여울 합류", 5, 6200);
    await log("여름여울 반복", 6, 9200);
    await sendInput(page, { kind: "tick", sourceId, sequence: 7, elapsedMs: 11300 });
    await expect.poll(async () => (await surfaceFrame(page, "timeline")).sequence).toBe(7);
  });
});
