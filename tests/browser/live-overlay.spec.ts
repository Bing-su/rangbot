import { expect, test } from "@playwright/test";

import { chooseSetting } from "./settings-controls";

const syntheticCast = (seconds: number) =>
  `[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:${seconds}:0:0:0:0`;

test("uses each field content catalog and clears only the reset content", async ({ page }) => {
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
  await page.goto("/tests/browser/live-overlay.html?multiple");
  const send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    sourceId = "fixture";
  await send({ kind: "inputStarted", sourceId });
  await send({
    kind: "log",
    sourceId,
    sequence: 1,
    elapsedMs: 0,
    imported: false,
    line: "[12:00:00.000] Territory 01:123:Example",
  });
  await send({
    kind: "log",
    sourceId,
    sequence: 2,
    elapsedMs: 0,
    imported: false,
    line: syntheticCast(1),
  });
  await send({ kind: "tick", sourceId, sequence: 3, elapsedMs: 1000 });
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
  await expect(page.getByText("Field watcher: stay clear")).toBeVisible();
  await send({
    kind: "log",
    sourceId,
    sequence: 4,
    elapsedMs: 1100,
    imported: false,
    line: "[12:00:00.000] ChatLog 00:0038::clearSecondary",
  });
  await expect(page.getByText("Field watcher: stay clear")).toHaveCount(0);
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
});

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
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
  await expect
    .poll(async () =>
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
      payload: unknown = JSON.parse(latest.slice("rangbot:overlay:".length));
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
      cell: [...context.getImageData(66, 177, 1, 1).data],
      size: [image.width, image.height],
      timeline: [...context.getImageData(8, 10, 1, 1).data],
    };
  });
  expect(pixels).toEqual({
    cell: [134, 212, 187, 255],
    size: [380, 440],
    timeline: [165, 216, 232, 255],
  });
  await page.getByRole("tab", { name: "Settings" }).click();
  await chooseSetting(page, "Overlay style", "Dark");
  await expect
    .poll(async () =>
      page.evaluate(async () => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (!Array.isArray(messages)) {
          return [];
        }
        const latest = String(messages.at(-1));
        if (!latest.startsWith("rangbot:overlay:")) {
          return [];
        }
        const payload: unknown = JSON.parse(latest.slice("rangbot:overlay:".length));
        if (
          typeof payload !== "object" ||
          payload === null ||
          typeof Reflect.get(payload, "image") !== "string"
        ) {
          return [];
        }
        const image = new Image(),
          canvas = document.createElement("canvas"),
          context = canvas.getContext("2d");
        image.src = `data:image/png;base64,${String(Reflect.get(payload, "image"))}`;
        await image.decode();
        context?.drawImage(image, 0, 0);
        return [...(context?.getImageData(8, 10, 1, 1).data ?? [])];
      }),
    )
    .toEqual([21, 94, 117, 255]);
  await page.locator("#overlay-frame").screenshot({ path: testInfo.outputPath("overlay.png") });
  await send({ elapsedMs: 1001, kind: "sourceLost", sequence: 4, sourceId });
  await expect
    .poll(async () =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toBe('rangbot:overlay:{"expiresMs":null,"image":null,"sequence":4,"sourceId":"fixture"}');
});

test("renders the selected overlay scale at matching resolution", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [],
      diagramSizes: number[] = [],
      // Capture the source canvas without changing the actual drawing.
      // oxlint-disable-next-line typescript/unbound-method
      originalDrawImage = CanvasRenderingContext2D.prototype.drawImage;
    Reflect.set(globalThis, "scaledFrames", messages);
    Reflect.set(globalThis, "diagramSizes", diagramSizes);
    Reflect.set(
      CanvasRenderingContext2D.prototype,
      "drawImage",
      function drawImage(
        this: CanvasRenderingContext2D,
        source: CanvasImageSource,
        ...args: number[]
      ) {
        if (source instanceof HTMLCanvasElement) {
          diagramSizes.push(source.width);
        }
        Reflect.apply(originalDrawImage, this, [source, ...args]);
      },
    );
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
  const sourceId = "scaled-fixture",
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
    line: syntheticCast(1),
    sequence: 2,
    sourceId,
  });
  await send({ elapsedMs: 1000, kind: "tick", sequence: 3, sourceId });
  await chooseSetting(page, "Game overlay size", "125%");
  await expect
    .poll(async () =>
      page.evaluate(async () => {
        const messages: unknown = Reflect.get(globalThis, "scaledFrames");
        if (!Array.isArray(messages)) {
          return [];
        }
        let frame: unknown = undefined;
        for (const message of messages as unknown[]) {
          if (typeof message === "string" && message.startsWith("rangbot:overlay:")) {
            frame = message;
          }
        }
        if (typeof frame !== "string") {
          return [];
        }
        const payload: unknown = JSON.parse(frame.slice("rangbot:overlay:".length));
        if (
          typeof payload !== "object" ||
          payload === null ||
          typeof Reflect.get(payload, "image") !== "string"
        ) {
          return [];
        }
        const image = new Image();
        image.src = `data:image/png;base64,${String(Reflect.get(payload, "image"))}`;
        await image.decode();
        return [image.width, image.height];
      }),
    )
    .toEqual([475, 550]);
  await expect
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "diagramSizes"))))
    .toContain("140");
});

const pendingImageFrame =
  /^rangbot:overlay:.*"image":"[^"]+".*"sequence":3,"sourceId":"fixture"\}$/;
const delayedImageCases = [
  {
    name: "does not publish an image that finishes decoding after source loss",
    lossSource: "fixture",
    expected:
      /^rangbot:overlay:\{"expiresMs":null,"image":null,"sequence":4,"sourceId":"fixture"\}$/,
  },
  {
    name: "publishes a pending image despite a record from a replaced source",
    lossSource: "previous",
    expected: pendingImageFrame,
  },
];

for (const { name, lossSource, expected } of delayedImageCases) {
  test(name, async ({ page }) => {
    await page.addInitScript(() => {
      const messages: string[] = [];
      // A controllable promise simulates an image decoding after the input is lost.
      const deferred = new Promise<void>((resolve) => {
        globalThis.addEventListener("finish-image", () => resolve());
      });
      Reflect.set(globalThis, "overlayMessages", messages);
      Reflect.set(globalThis, "finishImage", false);
      HTMLImageElement.prototype.decode = async () => {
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
    await send({ kind: "inputStarted", sourceId: "previous" });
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
      .poll(async () => page.evaluate(() => Reflect.get(globalThis, "finishImage") === true))
      .toBe(true);
    await send({ elapsedMs: 1001, kind: "sourceLost", sequence: 4, sourceId: lossSource });
    const postedMessages = await page.evaluate(async (): Promise<string[]> => {
      globalThis.dispatchEvent(new Event("finish-image"));
      // Let the drawing promise and its posting continuation settle before reading the history.
      await new Promise<void>((resolve) => globalThis.setTimeout(resolve, 0));
      const messages: unknown = Reflect.get(globalThis, "overlayMessages");
      return Array.isArray(messages) ? messages.map(String) : [];
    });
    expect(postedMessages.at(-1)).toMatch(expected);
    expect(postedMessages.some((message) => pendingImageFrame.test(message))).toBe(
      lossSource !== sourceId,
    );
  });
}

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
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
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
    .poll(async () =>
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
    const payload: unknown = JSON.parse(String(messages.at(-1)).slice("rangbot:overlay:".length));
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
    return [
      [...context.getImageData(32, 70, 1, 1).data],
      [...context.getImageData(100, 212, 1, 1).data],
    ];
  });
  expect(colors).toEqual([
    [134, 212, 187, 255],
    [134, 212, 187, 255],
  ]);
});

test("shows simultaneous live alerts and clears them on source loss", async ({ page }) => {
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
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: syntheticCast(5),
    sequence: 3,
    sourceId,
  });
  await send({ elapsedMs: 1001, kind: "tick", sequence: 4, sourceId });
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(page.getByText("Move left", { exact: true })).toBeVisible();
  await expect(page.getByText("Move right", { exact: true })).toBeVisible();
  await send({ elapsedMs: 1002, kind: "sourceLost", sequence: 5, sourceId });
  await expect(page.getByText("Move left", { exact: true })).not.toBeVisible();
  await expect(page.getByText("Move right", { exact: true })).not.toBeVisible();
});

test("summarizes alerts that do not fit the fixed overlay", async ({ page }) => {
  await page.addInitScript(() => {
    // Keep the original method so the test can observe real canvas painting.
    const painted: string[] = [],
      // oxlint-disable-next-line typescript/unbound-method
      original = CanvasRenderingContext2D.prototype.fillText;
    Reflect.set(globalThis, "paintedLabels", painted);
    CanvasRenderingContext2D.prototype.fillText = function fillText(text, ...args) {
      painted.push(text);
      return original.call(this, text, ...args);
    };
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
  for (let index = 0; index < 5; index += 1) {
    // Preserve the input sequence while sending each event.
    // oxlint-disable-next-line no-await-in-loop
    await send({
      elapsedMs: 1,
      imported: false,
      kind: "log",
      line: syntheticCast(3),
      sequence: index + 2,
      sourceId,
    });
  }
  await send({ elapsedMs: 1001, kind: "tick", sequence: 7, sourceId });
  await expect
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "paintedLabels"))))
    .toContain("+2 more alerts");
});

test("keeps a diagram readable when timeline rows and alerts compete for space", async ({
  page,
}) => {
  await page.addInitScript(() => {
    const sizes: number[] = [],
      labels: string[] = [],
      rowHeights: number[] = [],
      // Intercept painting while preserving the real renderer.
      {
        // oxlint-disable-next-line typescript/unbound-method
        drawImage,
        // oxlint-disable-next-line typescript/unbound-method
        fillRect: originalFillRect,
        // oxlint-disable-next-line typescript/unbound-method
        fillText: originalFillText,
      } = CanvasRenderingContext2D.prototype;
    Reflect.set(globalThis, "crowdedSizes", sizes);
    Reflect.set(globalThis, "crowdedLabels", labels);
    Reflect.set(globalThis, "rowHeights", rowHeights);
    // Canvas fillRect takes four coordinates by definition.
    CanvasRenderingContext2D.prototype.fillRect = function fillRect(left, top, width, height) {
      if (width === 244) {
        rowHeights.push(height);
      }
      originalFillRect.call(this, left, top, width, height);
    };
    Reflect.set(
      CanvasRenderingContext2D.prototype,
      "drawImage",
      function captureImage(
        this: CanvasRenderingContext2D,
        source: CanvasImageSource,
        ...args: number[]
      ) {
        if (source instanceof HTMLCanvasElement && args[2] !== undefined) {
          sizes.push(args[2]);
        }
        Reflect.apply(drawImage, this, [source, ...args]);
      },
    );
    CanvasRenderingContext2D.prototype.fillText = function fillText(text, ...args) {
      labels.push(text);
      return originalFillText.call(this, text, ...args);
    };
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
  await page.goto("/tests/browser/live-overlay.html?crowded=1");
  const sourceId = "crowded",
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
  for (let index = 0; index < 3; index += 1) {
    // Send casts in order so all three diagrams arrive at the same tick.
    // oxlint-disable-next-line no-await-in-loop
    await send({
      elapsedMs: 0,
      imported: false,
      kind: "log",
      line: syntheticCast(1),
      sequence: index + 2,
      sourceId,
    });
  }
  await send({ elapsedMs: 1000, kind: "tick", sequence: 5, sourceId });
  await expect
    .poll(async () =>
      page.evaluate(() => {
        const sizes: unknown = Reflect.get(globalThis, "crowdedSizes");
        if (!Array.isArray(sizes)) {
          return 0;
        }
        return Math.max(
          ...sizes.filter((size: unknown): size is number => typeof size === "number"),
        );
      }),
    )
    .toBeGreaterThanOrEqual(70);
  expect(await page.evaluate(() => String(Reflect.get(globalThis, "crowdedLabels")))).not.toContain(
    "more alerts",
  );
  await chooseSetting(page, "Overlay timeline density", "Compact");
  await expect
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "rowHeights"))))
    .toContain("22");
});
