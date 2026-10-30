/* oxlint-disable no-magic-numbers, max-statements, one-var -- This end-to-end fixture decodes a synthetic frame in input order. */
import { expect, test } from "@playwright/test";

const syntheticCast = (seconds: number) =>
  `[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:${seconds}:0:0:0:0`;

test("renders a live timeline and canvas instruction and clears them after loss", async ({
  page,
}, testInfo) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "overlayMessages", messages);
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
  await page.goto("/tests/browser/live-overlay.html");
  const sourceId = "fixture",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    zone = "[12:00:00.000] Territory 01:123:Example",
    cast = "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:1.00:0:0:0:0";
  await send({ kind: "inputStarted", sourceId });
  await send({ elapsedMs: 0, imported: false, kind: "log", line: zone, sequence: 1, sourceId });
  await send({ elapsedMs: 0, imported: false, kind: "log", line: cast, sequence: 2, sourceId });
  await send({ elapsedMs: 1000, kind: "tick", sequence: 3, sourceId });
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toContain('"sequence":3');
  const pixels = await page.evaluate(async () => {
    const messages: unknown = Reflect.get(globalThis, "overlayMessages");
    if (!Array.isArray(messages)) {
      throw new Error("No messages");
    }
    const latest = String(messages.at(-1)),
      payload: unknown = JSON.parse(latest.slice("cactbot3:overlay:".length));
    if (
      typeof payload !== "object" ||
      payload === null ||
      typeof Reflect.get(payload, "image") !== "string"
    ) {
      throw new Error("No rendered frame");
    }
    const image = new Image();
    image.id = "overlay-frame";
    image.src = `data:image/png;base64,${String(Reflect.get(payload, "image"))}`;
    await image.decode();
    document.body.append(image);
    const canvas = document.createElement("canvas"),
      context = canvas.getContext("2d");
    if (context === null) {
      throw new Error("Canvas unavailable");
    }
    canvas.width = image.width;
    canvas.height = image.height;
    context.drawImage(image, 0, 0);
    return {
      cell: [...context.getImageData(66, 207, 1, 1).data],
      size: [image.width, image.height],
      timeline: [...context.getImageData(8, 10, 1, 1).data],
    };
  });
  expect(pixels).toEqual({
    cell: [134, 212, 187, 255],
    size: [380, 440],
    timeline: [226, 232, 240, 255],
  });
  await page.locator("#overlay-frame").screenshot({ path: testInfo.outputPath("overlay.png") });
  await send({ elapsedMs: 1001, kind: "sourceLost", sequence: 4, sourceId });
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toBe('cactbot3:overlay:{"expiresMs":null,"image":null,"sequence":4,"sourceId":"fixture"}');
});

test("does not publish an image that finishes decoding after source loss", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    // A controllable promise simulates an image decoding after the input is lost.
    // oxlint-disable-next-line one-var, promise/avoid-new
    const deferred = new Promise<void>((resolve) => {
      globalThis.addEventListener("finish-image", () => resolve());
    });
    Reflect.set(globalThis, "overlayMessages", messages);
    Reflect.set(globalThis, "finishImage", false);
    HTMLImageElement.prototype.decode = () => {
      Reflect.set(globalThis, "finishImage", true);
      return deferred;
    };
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
  await page.goto("/tests/browser/live-overlay.html");
  const sourceId = "fixture",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      );
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:123:Example",
    sequence: 1,
    sourceId,
  });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:1.00:0:0:0:0",
    sequence: 2,
    sourceId,
  });
  await send({ elapsedMs: 1000, kind: "tick", sequence: 3, sourceId });
  await expect
    .poll(() => page.evaluate(() => Reflect.get(globalThis, "finishImage") === true))
    .toBe(true);
  await send({ elapsedMs: 1001, kind: "sourceLost", sequence: 4, sourceId });
  await page.evaluate(() => globalThis.dispatchEvent(new Event("finish-image")));
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toBe('cactbot3:overlay:{"expiresMs":null,"image":null,"sequence":4,"sourceId":"fixture"}');
});

test("sends the event-selected direction and matching image to the overlay", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "overlayMessages", messages);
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
  await page.goto("/tests/browser/live-overlay.html?dynamic=1");
  const sourceId = "fixture",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      );
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:123:Example",
    sequence: 1,
    sourceId,
  });
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: syntheticCast(3),
    sequence: 2,
    sourceId,
  });
  await send({ elapsedMs: 1001, kind: "tick", sequence: 3, sourceId });
  await expect(page.getByText("Move left", { exact: true })).toBeVisible();
  await send({
    elapsedMs: 1002,
    imported: false,
    kind: "log",
    line: syntheticCast(5),
    sequence: 4,
    sourceId,
  });
  await send({ elapsedMs: 2002, kind: "tick", sequence: 5, sourceId });
  await expect(page.getByText("Move right", { exact: true })).toBeVisible();
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toContain('"sequence":5');
  const colors = await page.evaluate(async () => {
    const messages: unknown = Reflect.get(globalThis, "overlayMessages");
    if (!Array.isArray(messages)) {
      throw new Error("No messages");
    }
    const payload: unknown = JSON.parse(String(messages.at(-1)).slice("cactbot3:overlay:".length));
    if (
      typeof payload !== "object" ||
      payload === null ||
      typeof Reflect.get(payload, "image") !== "string"
    ) {
      throw new Error("No rendered frame");
    }
    const image = new Image();
    image.src = `data:image/png;base64,${String(Reflect.get(payload, "image"))}`;
    await image.decode();
    const canvas = document.createElement("canvas"),
      context = canvas.getContext("2d");
    if (context === null) {
      throw new Error("Canvas unavailable");
    }
    canvas.width = image.width;
    canvas.height = image.height;
    context.drawImage(image, 0, 0);
    return [...context.getImageData(100, 70, 1, 1).data];
  });
  expect(colors).toEqual([134, 212, 187, 255]);
});
