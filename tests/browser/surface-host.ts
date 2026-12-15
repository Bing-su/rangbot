import type { InputFixture } from "$project/tests/helpers/input-fixture";
import type { Page } from "@playwright/test";
import { z } from "zod";

type BrowserHostEvent =
  | Pick<MessageEvent<unknown>, "data">
  | {
      additionalData: { kind: string; surface: string; capacity: number };
      getBuffer: () => ArrayBuffer;
    };

const descriptor = z.object({
  surface: z.enum(["timeline", "alerts"]),
  sourceId: z.string(),
  sequence: z.number(),
  frameId: z.number(),
  width: z.number(),
  height: z.number(),
  preview: z.boolean(),
});

// Emulate the native copy/ack boundary, retaining real Canvas pixels for assertions.
const installSurfaceHost = async (page: Page, rejectedCommand?: string): Promise<void> => {
  await page.addInitScript((rejected) => {
    const listeners = new Map<string, Set<(event: BrowserHostEvent) => void>>(),
      buffers = new Map<string, ArrayBuffer>(),
      messages: string[] = [],
      notify = (kind: string, event: BrowserHostEvent) => {
        for (const listener of listeners.get(kind) ?? []) {
          listener(event);
        }
      },
      reply = (data: InputFixture) => notify("message", { data }),
      present = (message: string) => {
        const data: unknown = JSON.parse(message.slice("rangbot:surface:".length));
        if (
          !(data instanceof Object) ||
          !("surface" in data && "width" in data && "height" in data && "frameId" in data)
        ) {
          throw new Error("Missing descriptor");
        }
        const name = String(data.surface),
          width = Number(data.width),
          height = Number(data.height),
          buffer = buffers.get(name),
          canvas = document.getElementById(`native-${name}`);
        if (buffer === undefined || !(canvas instanceof HTMLCanvasElement)) {
          throw new Error("Missing buffer");
        }
        canvas.width = width;
        canvas.height = height;
        canvas
          .getContext("2d")
          ?.putImageData(
            new ImageData(
              new Uint8ClampedArray(buffer.slice(0, width * height * 4)),
              width,
              height,
            ),
            0,
            0,
          );
        canvas.dataset.frame = JSON.stringify(data);
        const held = globalThis.holdSurfaceAck;
        if (held !== true && held !== name) {
          reply({
            kind: "surfacePresented",
            surface: name,
            frameId: Number(data.frameId),
            ok: true,
          });
        }
      },
      connect = () => {
        for (const surface of ["timeline", "alerts"]) {
          const buffer = new ArrayBuffer(5760000),
            canvas = document.createElement("canvas");
          canvas.id = `native-${surface}`;
          canvas.hidden = true;
          document.body.append(canvas);
          buffers.set(surface, buffer);
          notify("sharedbufferreceived", {
            additionalData: { kind: "overlayBuffer", surface, capacity: buffer.byteLength },
            getBuffer: () => buffer,
          });
        }
      },
      postMessage = (message: string) => {
        messages.push(message);
        if (message === rejected) {
          throw new Error("Mock host rejected the overlay command");
        }
        if (message === "rangbot:surfaces:connect") {
          connect();
        }
        if (message.startsWith("rangbot:surface:")) {
          present(message);
        }
        if (message.startsWith("rangbot:surface-preview:")) {
          reply({
            kind: "surfacePreviewStatus",
            surface: message.slice("rangbot:surface-preview:".length),
            ok: true,
          });
        }
        if (message.startsWith("rangbot:surface-clear:")) {
          const surface = message.slice("rangbot:surface-clear:".length),
            canvas = document.getElementById(`native-${surface}`);
          if (canvas instanceof HTMLCanvasElement) {
            canvas.getContext("2d")?.clearRect(0, 0, canvas.width, canvas.height);
          }
        }
        if (message === "rangbot:clear") {
          for (const surface of ["timeline", "alerts"]) {
            const canvas = document.getElementById(`native-${surface}`);
            if (canvas instanceof HTMLCanvasElement) {
              canvas.getContext("2d")?.clearRect(0, 0, canvas.width, canvas.height);
            }
          }
        }
      };
    globalThis.surfaceMessages = messages;
    globalThis.addEventListener("native-ack", (event) => {
      if (event instanceof CustomEvent) {
        notify("message", { data: event.detail });
      }
    });
    globalThis.addEventListener("message", (event: MessageEvent<unknown>) =>
      notify("message", event),
    );
    Reflect.set(globalThis, "chrome", {
      webview: {
        addEventListener: (kind: string, listener: (event: BrowserHostEvent) => void) => {
          const handlers = listeners.get(kind) ?? new Set<(event: BrowserHostEvent) => void>();
          handlers.add(listener);
          listeners.set(kind, handlers);
        },
        removeEventListener: (kind: string, listener: (event: BrowserHostEvent) => void) =>
          listeners.get(kind)?.delete(listener),
        postMessage,
        releaseBuffer: () => buffers.clear(),
      },
    });
  }, rejectedCommand);
};

const sendInput = async (page: Page, data: InputFixture): Promise<void> => {
  await page.evaluate<boolean, unknown>(
    (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
    data,
  );
};

const surfaceFrame = async (
  page: Page,
  surface: "timeline" | "alerts",
): Promise<z.infer<typeof descriptor>> => {
  // Connection creates the canvas before the first asynchronous presentation.
  const raw = await page.locator(`#native-${surface}[data-frame]`).getAttribute("data-frame");
  return descriptor.parse(JSON.parse(raw ?? "null"));
};

const surfaceMessages = async (page: Page): Promise<string[]> =>
  z.array(z.string()).parse(await page.evaluate(() => globalThis.surfaceMessages));

export { installSurfaceHost, sendInput, surfaceFrame, surfaceMessages };
