import { z } from "zod";

import chatRules from "./engine/chat-rules";
import inputProtocol from "./engine/input-protocol";
import overlayScale from "./overlay-scale";

interface HostBridge {
  addEventListener: (type: "message", listener: (event: MessageEvent<unknown>) => void) => void;
  removeEventListener: (type: "message", listener: (event: MessageEvent<unknown>) => void) => void;
  postMessage?: (message: string) => void;
}

const maximumStartPayloadLength = 65_536,
  maximumCombatantNameLength = 128,
  bridgeSchema = z.custom<HostBridge>(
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
  positionStatusSchema = z.strictObject({
    enabled: z.boolean(),
    kind: z.literal("positionStatus"),
    position: z.strictObject({ left: z.int32(), top: z.int32() }).optional(),
  }),
  positionRestoreSchema = z.strictObject({ kind: z.literal("positionRestore"), ok: z.boolean() }),
  scaleStatusSchema = z.strictObject({ kind: z.literal("scaleStatus"), ok: z.boolean() }),
  proximityRequestSchema = z.strictObject({
    sourceId: z.string().regex(/^[0-9a-f]{32}$/i),
    targetName: z.string().nonempty().max(maximumCombatantNameLength),
    watchId: z.number().int().positive(),
    zoneId: z
      .string()
      .regex(/^[0-9a-f]{1,8}$/i)
      .refine((value) => !/^0+$/.test(value)),
  }),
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
  listenPosition = (receive: (status: z.output<typeof positionStatusSchema>) => void) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const status = positionStatusSchema.safeParse(event.data);
        if (status.success) {
          receive(status.data);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {};
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  listenPositionRestore = (receive: (ok: boolean) => void) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const result = positionRestoreSchema.safeParse(event.data);
        if (result.success) {
          receive(result.data.ok);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {};
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  listenScale = (receive: (ok: boolean) => void) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const result = scaleStatusSchema.safeParse(event.data);
        if (result.success) {
          receive(result.data.ok);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {};
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  setScale = (scale: unknown) => {
    const bridge = findBridge(),
      parsed = overlayScale.schema.safeParse(scale);
    if (
      bridge === undefined ||
      !bridge.success ||
      !parsed.success ||
      typeof bridge.data.postMessage !== "function"
    ) {
      return false;
    }
    try {
      // The host validates the same bounded scale values independently.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`cactbot3:scale:${parsed.data}`);
      return true;
    } catch {
      return false;
    }
  },
  restorePosition = (position: unknown) => {
    const bridge = findBridge(),
      parsed = z.strictObject({ left: z.int32(), top: z.int32() }).safeParse(position);
    if (
      bridge === undefined ||
      !bridge.success ||
      !parsed.success ||
      typeof bridge.data.postMessage !== "function"
    ) {
      return false;
    }
    try {
      // WebView2 accepts a single local host message.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`cactbot3:position:set:${parsed.data.left},${parsed.data.top}`);
      return true;
    } catch {
      return false;
    }
  },
  setPositioning = (enabled: boolean) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return false;
    }
    try {
      let message = "cactbot3:position:off";
      if (enabled) {
        message = "cactbot3:position:on";
      }
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(message);
      return true;
    } catch {
      return false;
    }
  },
  requestStart = (rules: unknown) => {
    const bridge = findBridge(),
      parsed = chatRules.rulesSchema.safeParse(rules);
    if (
      bridge === undefined ||
      !bridge.success ||
      !parsed.success ||
      typeof bridge.data.postMessage !== "function"
    ) {
      return false;
    }
    try {
      const encoded = JSON.stringify(parsed.data);
      if (encoded.length > maximumStartPayloadLength) {
        return false;
      }
      // WebView2's postMessage takes one argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`cactbot3:start:${encoded}`);
      return true;
    } catch {
      return false;
    }
  },
  requestProximity = (request: unknown) => {
    const bridge = findBridge(),
      parsed = proximityRequestSchema.safeParse(request);
    if (
      bridge === undefined ||
      !bridge.success ||
      typeof bridge.data.postMessage !== "function" ||
      !parsed.success
    ) {
      return false;
    }
    try {
      const { sourceId, watchId, zoneId, targetName } = parsed.data;
      // WebView2 uses a single argument for host messages.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`cactbot3:proximity:${sourceId}:${watchId}:${zoneId}:${targetName}`);
      return true;
    } catch {
      return false;
    }
  },
  listenInput = (
    receive: (
      event: z.output<typeof inputProtocol> | z.output<typeof startSchema> | "invalid",
    ) => void,
    onConnecting: () => void,
    startRequest: () => boolean,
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
          [
            "inputStarted",
            "inputConfigError",
            "log",
            "tick",
            "reset",
            "sourceLost",
            "proximity",
            "zoneSnapshot",
          ].includes(String(Reflect.get(event.data, "kind")))
        ) {
          receive("invalid");
        }
      };
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return () => {};
    }
    bridge.data.addEventListener("message", onMessage);
    onConnecting();
    if (!startRequest()) {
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
  hostSpike = {
    listen,
    listenInput,
    listenOverlay,
    listenPosition,
    listenPositionRestore,
    listenScale,
    requestProximity,
    requestStart,
    restorePosition,
    sendOverlay,
    setPositioning,
    setScale,
  };

export default hostSpike;
