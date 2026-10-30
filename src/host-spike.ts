import { z } from "zod";

import inputProtocol from "./engine/input-protocol";

interface HostBridge {
  addEventListener: (type: "message", listener: (event: MessageEvent<unknown>) => void) => void;
  removeEventListener: (type: "message", listener: (event: MessageEvent<unknown>) => void) => void;
  postMessage?: (message: string) => void;
}

const bridgeSchema = z.custom<HostBridge>(
    (value) =>
      typeof value === "object" &&
      value !== null &&
      typeof Reflect.get(value, "addEventListener") === "function" &&
      typeof Reflect.get(value, "removeEventListener") === "function",
  ),
  shapesSchema = z.strictObject({
    networkCast: z.number().int().nonnegative(),
    networkZone: z.number().int().nonnegative(),
    parsedCast: z.number().int().nonnegative(),
    parsedZone: z.number().int().nonnegative(),
  }),
  countsSchema = z.strictObject({
    imported: z.number().int().nonnegative(),
    kind: z.literal("spikeCounts"),
    live: z.number().int().nonnegative(),
    shapes: shapesSchema.optional(),
  }),
  startSchema = z.strictObject({
    kind: z.literal("inputStarted"),
    sourceId: z.string().nonempty(),
  }),
  overlayStatusSchema = z.strictObject({ kind: z.literal("overlayStatus"), ok: z.boolean() }),
  findBridge = () => {
    const chrome: unknown = Reflect.get(globalThis, "chrome");
    if (typeof chrome !== "object" || chrome === null) {
      return undefined;
    }
    return bridgeSchema.safeParse(Reflect.get(chrome, "webview"));
  },
  listen = (receive: (counts: z.output<typeof countsSchema>) => void) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const parsed = countsSchema.safeParse(event.data);
        if (parsed.success) {
          receive(parsed.data);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {};
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  listenOverlay = (receive: (ok: boolean) => void) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const status = overlayStatusSchema.safeParse(event.data);
        if (status.success) {
          receive(status.data.ok);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {};
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  listenInput = (
    receive: (
      event: z.output<typeof inputProtocol> | z.output<typeof startSchema> | "invalid",
    ) => void,
  ) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const start = startSchema.safeParse(event.data),
          input = inputProtocol.safeParse(event.data);
        if (start.success) {
          receive(start.data);
        } else if (input.success) {
          receive(input.data);
        } else if (
          typeof event.data === "object" &&
          event.data !== null &&
          ["inputStarted", "log", "tick", "reset", "sourceLost"].includes(
            String(Reflect.get(event.data, "kind")),
          )
        ) {
          receive("invalid");
        }
      };
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return () => {};
    }
    bridge.data.addEventListener("message", onMessage);
    try {
      // WebView2's postMessage takes one argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage("cactbot3:start");
    } catch {
      receive("invalid");
    }
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  sendOverlay = (
    frame:
      | {
          expiresMs: number | undefined;
          image: string | undefined;
          sequence: number;
          sourceId: string;
        }
      | undefined,
  ) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return undefined;
    }
    try {
      let message = "cactbot3:clear";
      if (frame !== undefined) {
        message = `cactbot3:overlay:${JSON.stringify(frame, (_key, value: unknown) => {
          if (value === undefined) {
            // The host protocol requires explicit nulls for an empty display.
            // oxlint-disable-next-line unicorn/no-null
            return null;
          }
          return value;
        })}`;
      }
      // WebView2's postMessage takes one argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(message);
      return true;
    } catch {
      return false;
    }
  },
  hostSpike = { listen, listenInput, listenOverlay, sendOverlay };

export default hostSpike;
