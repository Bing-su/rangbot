// Pixel coordinates and RGBA values verify the rendered grid.
import { expect, test } from "@playwright/test";

import { sourceUrl } from "./servers";

test.use({ baseURL: sourceUrl });

test("draws a sector across zero degrees alongside a safe marker", async ({ page }) => {
  await page.goto("/tests/browser/arena.html?sector=1");
  await expect(page.getByText("Avoid the upper sector; move down")).toBeVisible();
  await expect
    .poll(async () =>
      page.locator("canvas").evaluate((element) => {
        if (!(element instanceof HTMLCanvasElement)) {
          throw new Error("Expected a canvas");
        }
        const context = element.getContext("2d");
        if (context === null) {
          throw new Error("Canvas unavailable");
        }
        return [
          [...context.getImageData(56, 30, 1, 1).data],
          [...context.getImageData(56, 90, 1, 1).data],
          [...context.getImageData(25, 56, 1, 1).data],
        ];
      }),
    )
    .toEqual([
      [239, 68, 68, 255],
      [134, 212, 187, 255],
      [0, 0, 0, 0],
    ]);
});

test("shows the text equivalent and highlights the northeast cell", async ({ page }) => {
  await page.goto("/tests/browser/arena.html");
  const canvas = page.locator("canvas"),
    pixels = await canvas.evaluate((element) => {
      if (!(element instanceof HTMLCanvasElement)) {
        throw new Error("Expected a canvas");
      }
      const context = element.getContext("2d"),
        scale = element.width / 112;
      if (context === null) {
        throw new Error("Canvas unavailable");
      }
      return [
        [...context.getImageData(78 * scale, 30 * scale, 1, 1).data],
        [...context.getImageData(30 * scale, 30 * scale, 1, 1).data],
      ];
    });
  await expect(page.getByText("Move to the northeast cell")).toBeVisible();
  await expect(canvas).toHaveAttribute("aria-hidden", "true");
  expect(pixels).toEqual([
    [134, 212, 187, 255],
    [37, 55, 62, 255],
  ]);
});

test("renders northeast correctly when north points right", async ({ page }) => {
  await page.goto("/tests/browser/arena.html?orientation=right");
  const pixels = await page.locator("canvas").evaluate((element) => {
    if (!(element instanceof HTMLCanvasElement)) {
      throw new Error("Expected a canvas");
    }
    const context = element.getContext("2d"),
      scale = element.width / 112;
    if (context === null) {
      throw new Error("Canvas unavailable");
    }
    return [
      [...context.getImageData(78 * scale, 78 * scale, 1, 1).data],
      [...context.getImageData(78 * scale, 30 * scale, 1, 1).data],
      [...context.getImageData(96 * scale, 0, 16 * scale, 112 * scale).data].some(
        (value, index) => index % 4 === 3 && value > 0,
      ),
    ];
  });
  expect(pixels).toEqual([[134, 212, 187, 255], [37, 55, 62, 255], true]);
  await expect(page.getByText("Move to the northeast cell")).toBeVisible();
});

for (const [kind, query] of [
  ["3×3 grid", "orientation=right"],
  ["arena scene", "orientation=right&scene=1"],
] as const) {
  test(`marks the right edge with N in the rotated ${kind}`, async ({ page }) => {
    await page.addInitScript(() => {
      const textCalls: [string, number, number][] = [];
      Reflect.set(globalThis, "arenaTextCalls", textCalls);
      // oxlint-disable-next-line typescript/unbound-method
      const original = CanvasRenderingContext2D.prototype.fillText;
      CanvasRenderingContext2D.prototype.fillText = function fillText(
        this: CanvasRenderingContext2D,
        ...args: [text: string, x: number, y: number, maxWidth?: number]
      ) {
        const [text, x, y] = args;
        textCalls.push([text, x, y]);
        Reflect.apply(original, this, args);
      };
    });
    await page.goto(`/tests/browser/arena.html?${query}`);
    await expect
      .poll(async () => page.evaluate((): unknown => Reflect.get(globalThis, "arenaTextCalls")))
      .toContainEqual(["N", 104, 56]);
  });
}

test("redraws for a changed display scale", async ({ page }) => {
  await page.goto("/tests/browser/arena.html");
  await page.evaluate(() => {
    Object.defineProperty(globalThis, "devicePixelRatio", { configurable: true, value: 2 });
    globalThis.dispatchEvent(new Event("resize"));
  });
  await expect(page.locator("canvas")).toHaveAttribute("width", "224");
  const pixel = await page.locator("canvas").evaluate((element) => {
    if (!(element instanceof HTMLCanvasElement)) {
      throw new Error("Expected a canvas");
    }
    const context = element.getContext("2d");
    if (context === null) {
      throw new Error("Canvas unavailable");
    }
    return [...context.getImageData(156, 60, 1, 1).data];
  });
  expect(pixel).toEqual([134, 212, 187, 255]);
});

test("renders a scene with mixed shapes and a local image", async ({ page }) => {
  await page.goto("/tests/browser/arena.html?scene=1");
  const canvas = page.locator("canvas");
  await expect
    .poll(async () =>
      canvas.evaluate((element) => {
        if (!(element instanceof HTMLCanvasElement)) {
          throw new Error("Expected a canvas");
        }
        const context = element.getContext("2d");
        if (context === null) {
          throw new Error("Canvas unavailable");
        }
        return [...context.getImageData(56, 56, 1, 1).data];
      }),
    )
    .toEqual([134, 212, 187, 255]);
  await expect(page.getByText("Instruction image failed")).toHaveCount(0);
  // Sample the remaining elements after the asynchronous image has decoded.
  const colors = await canvas.evaluate((element) => {
    if (!(element instanceof HTMLCanvasElement)) {
      throw new Error("Expected a canvas");
    }
    const context = element.getContext("2d");
    if (context === null) {
      throw new Error("Canvas unavailable");
    }
    return [
      [...context.getImageData(56, 11, 1, 1).data],
      [...context.getImageData(22, 84, 1, 1).data],
      [...context.getImageData(90, 90, 1, 1).data],
    ];
  });
  expect(colors[0]).toEqual([255, 221, 0, 255]);
  expect(colors[1]).toEqual([255, 0, 0, 255]);
  expect(colors[2]).not.toEqual([37, 55, 62, 255]);
});

test("keeps the text equivalent when an image cannot be decoded", async ({ page }) => {
  await page.goto("/tests/browser/arena.html?broken=1");
  await expect(page.getByText("Center circle; triangle left, image right")).toBeVisible();
  await expect(page.getByRole("status")).toHaveText("Instruction image failed");
});

test("draws semantic safe and danger markers and a directional path", async ({ page }) => {
  await page.goto("/tests/browser/arena.html?semantic=1");
  const canvas = page.locator("canvas");
  await expect
    .poll(async () =>
      canvas.evaluate((element) => {
        if (!(element instanceof HTMLCanvasElement)) {
          throw new Error("Expected a canvas");
        }
        const context = element.getContext("2d");
        if (context === null) {
          throw new Error("Canvas unavailable");
        }
        return [...context.getImageData(56, 56, 1, 1).data];
      }),
    )
    .toEqual([239, 68, 68, 255]);
  await expect(page.getByText("Move left; avoid the center")).toBeVisible();
  // Check the semantic destination after the diagram has drawn.
  const pixels = await canvas.evaluate((element) => {
    if (!(element instanceof HTMLCanvasElement)) {
      throw new Error("Expected a canvas");
    }
    const context = element.getContext("2d");
    if (context === null) {
      throw new Error("Canvas unavailable");
    }
    return [...context.getImageData(22, 33, 1, 1).data];
  });
  expect(pixels).toEqual([134, 212, 187, 255]);
});

test("draws labeled markers with a text equivalent", async ({ page }) => {
  await page.addInitScript(() => {
    const painted: string[] = [],
      // Invoke the original method with the active canvas context.
      // oxlint-disable-next-line typescript/unbound-method
      original = CanvasRenderingContext2D.prototype.fillText;
    Reflect.set(globalThis, "markerLabels", painted);
    CanvasRenderingContext2D.prototype.fillText = function fillText(text, ...args) {
      painted.push(text);
      return original.call(this, text, ...args);
    };
  });
  await page.goto("/tests/browser/arena.html?labels=1");
  await expect(page.getByText("Go to A; avoid 12")).toBeVisible();
  await expect
    .poll(async () => page.evaluate(() => String(Reflect.get(globalThis, "markerLabels"))))
    .toBe("A,12");
});
