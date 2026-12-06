import { expect, test } from "@playwright/test";
import type { Page } from "@playwright/test";

import { sourceUrl } from "./servers";
import { chooseSetting } from "./settings-controls";
import { installSurfaceHost, sendInput, surfaceFrame, surfaceMessages } from "./surface-host";

test.use({ baseURL: sourceUrl });

const sourceId = "fixture",
  cast = (seconds = 1) =>
    `[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:${seconds}:0:0:0:0`,
  log = async (page: Page, line: string, sequence: number, elapsedMs = 0) =>
    sendInput(page, { kind: "log", sourceId, sequence, elapsedMs, imported: false, line }),
  start = async (page: Page, query = "") => {
    await installSurfaceHost(page);
    await page.goto(`/tests/browser/live-overlay.html${query}`);
    await sendInput(page, { kind: "inputStarted", sourceId });
    await log(page, "[12:00:00.000] Territory 01:123:Example", 1);
    await log(page, cast(), 2);
    await sendInput(page, { kind: "tick", sourceId, sequence: 3, elapsedMs: 1000 });
    await expect.poll(async () => (await surfaceFrame(page, "alerts")).sequence).toBe(3);
  },
  keepInputAlive = async (page: Page) => {
    // Styling assertions need a continuing host stream, even on a slow test worker.
    await page.evaluate(() => {
      let sequence = 4;
      const timer = window.setInterval(() => {
        globalThis.dispatchEvent(
          new MessageEvent("message", {
            data: {
              kind: "tick",
              sourceId: "fixture",
              sequence,
              elapsedMs: 1000 + (sequence - 3) * 250,
            },
          }),
        );
        sequence += 1;
      }, 250);
      globalThis.keepInputAlive = timer;
    });
  },
  pixels = async (page: Page, surface: string) =>
    page.locator(`#native-${surface}`).evaluate((element) => {
      if (!(element instanceof HTMLCanvasElement)) {
        throw new Error("Missing canvas");
      }
      const data = element.getContext("2d")?.getImageData(0, 0, element.width, element.height).data;
      if (data === undefined) {
        throw new Error("Missing pixels");
      }
      return {
        width: element.width,
        height: element.height,
        opaque: data.some((alpha, index) => index % 4 === 3 && alpha > 0),
        green: data.filter((value, index) => index % 4 === 1 && value === 212).length,
      };
    });

test("shows live input preparation errors with the encounter ID and cause", async ({ page }) => {
  await installSurfaceHost(page);
  await page.goto("/tests/browser/live-overlay.html?invalid-content");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Plugin Log", exact: true }).click();
  await expect(page.getByText("Could not prepare live input.")).toBeVisible();
  await expect(
    page.getByText("primary: Encounter trigger IDs must be nonempty and unique"),
  ).toBeVisible();
});

test("opens the app and reports an invalid settings encounter timeline in source mode", async ({
  page,
}) => {
  await installSurfaceHost(page);
  await page.route(
    (url) => url.pathname.endsWith("/r12s/timeline.kdl") && url.searchParams.has("raw"),
    async (route) => {
      await route.fulfill({ contentType: "text/javascript", body: 'export default "broken-kdl";' });
    },
  );
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "Rangbot", exact: true })).toBeVisible();
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Plugin Log", exact: true }).click();
  await expect(page.getByText("dt-raid-r12s: Expected one timeline root")).toBeVisible();
});

test("streams independent timeline and instruction surfaces without PNG encoding", async ({
  page,
}) => {
  await start(page);
  expect(await pixels(page, "timeline")).toMatchObject({ width: 380, opaque: true });
  expect(await pixels(page, "alerts")).toMatchObject({ width: 560, opaque: true });
  expect((await pixels(page, "alerts")).green).toBeGreaterThan(100);
  expect(
    (await surfaceMessages(page)).some(
      (message) => message.startsWith("rangbot:overlay:") || message.includes('"image":'),
    ),
  ).toBe(false);
  await sendInput(page, { kind: "sourceLost", sourceId, sequence: 4, elapsedMs: 1001 });
  await expect.poll(async () => (await pixels(page, "timeline")).opaque).toBe(false);
  await expect.poll(async () => (await pixels(page, "alerts")).opaque).toBe(false);
});

test("animates timers between observations without advancing engine delivery", async ({ page }) => {
  await start(page);
  const before = await page
    .locator("#native-timeline")
    .evaluate((element) => (element instanceof HTMLCanvasElement ? element.toDataURL() : ""));
  await expect
    .poll(async () =>
      page
        .locator("#native-timeline")
        .evaluate((element) => (element instanceof HTMLCanvasElement ? element.toDataURL() : "")),
    )
    .not.toBe(before);
  expect((await surfaceFrame(page, "timeline")).sequence).toBe(3);
  await expect
    .poll(
      async () =>
        (await surfaceMessages(page)).filter(
          (message) => message.startsWith("rangbot:surface:") && message.includes('"sequence":3'),
        ).length,
    )
    .toBeGreaterThan(6);
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
});

test("refreshes static alert validity without reading its pixels again", async ({ page }) => {
  await start(page);
  const initial = await surfaceFrame(page, "alerts");
  await page.evaluate(() => {
    // Keep the native method unbound so the wrapper can retain each canvas as its receiver.
    // oxlint-disable-next-line typescript/unbound-method
    const read = CanvasRenderingContext2D.prototype.getImageData;
    globalThis.alertReads = 0;
    CanvasRenderingContext2D.prototype.getImageData = function (...args) {
      if (this.canvas.width === 560) {
        globalThis.alertReads = Number(globalThis.alertReads) + 1;
      }
      return read.apply(this, args);
    };
  });
  await keepInputAlive(page);
  await expect.poll(async () => (await surfaceFrame(page, "alerts")).sequence).toBeGreaterThan(3);
  expect((await surfaceFrame(page, "alerts")).frameId).toBeGreaterThan(initial.frameId);
  expect(await page.evaluate(() => Number(globalThis.alertReads))).toBe(0);
  // Continuing observations must still remove the alert at its own deadline.
  await expect
    .poll(async () => (await surfaceFrame(page, "alerts")).height, { timeout: 8000 })
    .toBe(1);
});

test("updates the clock and checkpoint after the last timeline row disappears", async ({
  page,
}) => {
  await start(page);
  await sendInput(page, { kind: "tick", sourceId, sequence: 4, elapsedMs: 30000 });
  await expect.poll(async () => (await surfaceFrame(page, "timeline")).sequence).toBe(4);
  const before = await page
    .locator("#native-timeline")
    .evaluate((element) => (element instanceof HTMLCanvasElement ? element.toDataURL() : ""));
  await sendInput(page, { kind: "tick", sourceId, sequence: 5, elapsedMs: 31000 });
  await expect.poll(async () => (await surfaceFrame(page, "timeline")).sequence).toBe(5);
  await expect
    .poll(async () =>
      page
        .locator("#native-timeline")
        .evaluate((element) => (element instanceof HTMLCanvasElement ? element.toDataURL() : "")),
    )
    .not.toBe(before);
  expect((await surfaceFrame(page, "timeline")).height).toBe(440);
});

test("redraws after a cancelled decode even when the visible alert returns to its cached state", async ({
  page,
}) => {
  await page.addInitScript(() => {
    // Hold only the new icon; the initial alert must already have a committed image.
    // oxlint-disable-next-line typescript/unbound-method
    const original = HTMLImageElement.prototype.decode;
    HTMLImageElement.prototype.decode = async function decode() {
      if (globalThis.holdDecode === true) {
        globalThis.decodeWaiting = true;
        await new Promise<void>((resolve) =>
          globalThis.addEventListener("finish-image", () => resolve(), { once: true }),
        );
      }
      await original.call(this);
    };
  });
  await start(page, "?transient");
  const initial = await page
    .locator("#native-alerts")
    .evaluate((element) => (element instanceof HTMLCanvasElement ? element.toDataURL() : ""));
  await page.evaluate(() => {
    globalThis.holdDecode = true;
    // These observations share a task so drawing starts with both the new size and temporary alert.
    for (const data of [
      {
        kind: "positionStatus",
        surface: "alerts",
        enabled: false,
        size: { width: 600, height: 440 },
      },
      {
        kind: "log",
        sourceId: "fixture",
        sequence: 4,
        elapsedMs: 1001,
        imported: false,
        line: "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCE:Test:40000001:Boss:1:0:0:0:0",
      },
    ]) {
      globalThis.dispatchEvent(new MessageEvent("message", { data }));
    }
  });
  await page.waitForFunction(() => globalThis.decodeWaiting === true);
  await page.evaluate(() => {
    for (const data of [
      {
        kind: "positionStatus",
        surface: "alerts",
        enabled: false,
        size: { width: 560, height: 440 },
      },
      { kind: "tick", sourceId: "fixture", sequence: 5, elapsedMs: 2000 },
    ]) {
      globalThis.dispatchEvent(new MessageEvent("message", { data }));
    }
  });
  await page.evaluate(() => {
    globalThis.holdDecode = false;
    globalThis.dispatchEvent(new Event("finish-image"));
  });
  await expect.poll(async () => (await surfaceFrame(page, "alerts")).sequence).toBe(5);
  expect((await surfaceFrame(page, "alerts")).width).toBe(560);
  expect(
    await page
      .locator("#native-alerts")
      .evaluate((element) => (element instanceof HTMLCanvasElement ? element.toDataURL() : "")),
  ).toBe(initial);
});

test("scales content inside fixed surfaces and changes only timeline theme", async ({ page }) => {
  await start(page);
  await keepInputAlive(page);
  await chooseSetting(page, "Text and icon scale", "125%");
  await expect.poll(async () => (await surfaceFrame(page, "timeline")).width).toBe(380);
  await expect.poll(async () => (await surfaceFrame(page, "alerts")).width).toBe(560);
  // An opaque backdrop lets this check compare theme RGB without alpha-rounding differences.
  await page.getByRole("spinbutton", { name: "Background opacity" }).fill("100");
  await page.getByRole("spinbutton", { name: "Background opacity" }).press("Tab");
  await chooseSetting(page, "Overlay style", "Dark");
  await expect
    .poll(async () =>
      page
        .locator("#native-timeline")
        .evaluate((element) =>
          element instanceof HTMLCanvasElement
            ? [...(element.getContext("2d")?.getImageData(1, 1, 1, 1).data ?? [])].slice(0, 3)
            : [],
        ),
    )
    .toEqual([17, 22, 28]);
});

test("waits for each surface acknowledgement without accumulating frames", async ({ page }) => {
  await start(page);
  const held = await page.evaluate(() => {
    // Read the baseline before holding acknowledgements in the same browser task.
    const frame = document.getElementById("native-timeline")?.dataset.frame;
    if (frame === undefined) {
      throw new Error("Missing timeline frame");
    }
    globalThis.holdSurfaceAck = true;
    return frame;
  });
  await expect
    .poll(async () => page.locator("#native-timeline").getAttribute("data-frame"))
    .not.toBe(held);
  const pending = await surfaceFrame(page, "timeline");
  await log(page, cast(5), 4, 1200);
  await sendInput(page, { kind: "tick", sourceId, sequence: 5, elapsedMs: 2200 });
  expect((await surfaceFrame(page, "timeline")).frameId).toBe(pending.frameId);
  await page.evaluate((frame) => {
    globalThis.holdSurfaceAck = false;
    globalThis.dispatchEvent(
      new CustomEvent("native-ack", {
        detail: {
          kind: "surfacePresented",
          surface: frame.surface,
          frameId: frame.frameId,
          ok: true,
        },
      }),
    );
  }, pending);
  await expect.poll(async () => (await surfaceFrame(page, "timeline")).sequence).toBe(5);
});

test("does not repaint a canvas while the host is still reading its previous frame", async ({
  page,
}) => {
  await start(page);
  const previous = await page.evaluate(() => {
    // Read the baseline and hold replies in the same task as installing the paint counter.
    const frame = document.getElementById("native-timeline")?.dataset.frame;
    if (frame === undefined) {
      throw new Error("Missing timeline frame");
    }
    // Count one live row, excluding settings samples and native pixel-copy canvases.
    // oxlint-disable-next-line typescript/unbound-method
    const original = CanvasRenderingContext2D.prototype.fillText;
    globalThis.timelinePaints = 0;
    CanvasRenderingContext2D.prototype.fillText = function fillText(
      this: CanvasRenderingContext2D,
      text: string,
      ...args: [number, number, number?]
    ) {
      if (text === "Incoming attack") {
        globalThis.timelinePaints = Number(globalThis.timelinePaints) + 1;
      }
      original.call(this, text, ...args);
    };
    globalThis.holdSurfaceAck = "timeline";
    return frame;
  });
  await expect
    .poll(async () => page.locator("#native-timeline").getAttribute("data-frame"))
    .not.toBe(previous);
  const unchanged = await page.evaluate(async () => {
    const before: unknown = globalThis.timelinePaints;
    await new Promise<void>((resolve) => globalThis.setTimeout(resolve, 200));
    return { before, after: Number(globalThis.timelinePaints) };
  });
  expect(unchanged.after).toBeGreaterThan(0);
  expect(unchanged.after).toBe(unchanged.before);
});

test("uses each content catalog and clears only reset content", async ({ page }) => {
  await start(page, "?multiple");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
  await expect(page.getByText("Field watcher: stay clear")).toBeVisible();
  await log(page, "[12:00:00.000] ChatLog 00:0038::clearSecondary", 4, 1100);
  await expect(page.getByText("Field watcher: stay clear")).toHaveCount(0);
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
});

test("keeps dynamic alert diagrams under their own messages", async ({ page }) => {
  await start(page, "?dynamic");
  await log(page, cast(3), 4, 1001);
  await sendInput(page, { kind: "tick", sourceId, sequence: 5, elapsedMs: 2001 });
  await log(page, cast(5), 6, 2002);
  await sendInput(page, { kind: "tick", sourceId, sequence: 7, elapsedMs: 3002 });
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Move left", { exact: true })).toBeVisible();
  await expect(page.getByText("Move right", { exact: true })).toBeVisible();
  await expect.poll(async () => (await surfaceFrame(page, "alerts")).sequence).toBe(7);
  expect((await pixels(page, "alerts")).height).toBeGreaterThan(330);
});

test("keeps diagram space independent of a crowded timeline", async ({ page }) => {
  await start(page, "?crowded");
  expect((await pixels(page, "timeline")).height).toBeGreaterThan(190);
  expect((await pixels(page, "alerts")).green).toBeGreaterThan(100);
});

test("clears a timed-out surface while the other surface keeps animating", async ({ page }) => {
  await start(page);
  await page.evaluate(() => {
    globalThis.holdSurfaceAck = "alerts";
  });
  await keepInputAlive(page);
  await expect.poll(async () => surfaceMessages(page)).toContain("rangbot:surface-clear:alerts");
  expect((await pixels(page, "alerts")).opaque).toBe(false);
  expect((await pixels(page, "timeline")).opaque).toBe(true);
  await page.evaluate(() => {
    const timer = globalThis.keepInputAlive;
    if (timer !== undefined) {
      globalThis.clearInterval(timer);
    }
  });
});

test("keeps alert text when an instruction image fails to decode", async ({ page }) => {
  await page.addInitScript(() => {
    HTMLImageElement.prototype.decode = async () => {
      throw new Error("Decode failed");
    };
  });
  await start(page);
  expect(await pixels(page, "alerts")).toMatchObject({ opaque: true });
  expect((await pixels(page, "alerts")).height).toBe(440);
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
});

for (const lossSource of [sourceId, "previous"]) {
  test(`handles decoding after loss from ${lossSource}`, async ({ page }) => {
    await installSurfaceHost(page);
    await page.addInitScript(() => {
      // Preserve the receiver while delaying a real decode across source replacement.
      // oxlint-disable-next-line typescript/unbound-method
      const original = HTMLImageElement.prototype.decode;
      HTMLImageElement.prototype.decode = async function decode() {
        if (globalThis.decodeReleased !== true) {
          await new Promise<void>((resolve) =>
            globalThis.addEventListener("finish-image", () => resolve(), { once: true }),
          );
        }
        await original.call(this);
      };
    });
    await page.goto("/tests/browser/live-overlay.html");
    await sendInput(page, { kind: "inputStarted", sourceId });
    await log(page, "[12:00:00.000] Territory 01:123:Example", 1);
    await log(page, cast(), 2);
    await sendInput(page, { kind: "tick", sourceId, sequence: 3, elapsedMs: 1000 });
    await sendInput(page, {
      kind: "sourceLost",
      sourceId: lossSource,
      sequence: 4,
      elapsedMs: 1001,
    });
    await page.evaluate(() => {
      globalThis.decodeReleased = true;
      globalThis.dispatchEvent(new Event("finish-image"));
    });
    if (lossSource === sourceId) {
      await expect
        .poll(async () =>
          (await surfaceMessages(page)).some(
            (message) =>
              message.startsWith("rangbot:surface:") &&
              message.includes('"surface":"alerts"') &&
              message.includes('"sequence":3'),
          ),
        )
        .toBe(false);
    } else {
      await expect.poll(async () => (await surfaceFrame(page, "alerts")).sequence).toBe(3);
    }
  });
}
