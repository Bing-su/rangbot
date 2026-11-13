import { chatRules } from "$src/engine/chat/chat-rules";
import { inputProtocol } from "$src/engine/input/input-protocol";
import { type IssuedPositionRequest, positionQuery } from "$src/engine/input/position-query";
import { overlayScale } from "$src/lib/overlay/overlay-scale";
import { surfaceSize } from "$src/lib/overlay/surface-size";
import { z } from "zod";

import {
  countsSchema,
  diagnosticResponse,
  overlayStatusSchema,
  packetCaptureSchema,
  pluginLogSchema,
  positionRestoreSchema,
  positionStatusSchema,
  replayStatusSchema,
  scaleStatusSchema,
  startSchema,
} from "./host-messages";

interface HostBridge {
  addEventListener: {
    (type: "message", listener: (event: MessageEvent<unknown>) => void): void;
    (type: "sharedbufferreceived", listener: (event: unknown) => void): void;
  };
  removeEventListener: {
    (type: "message", listener: (event: MessageEvent<unknown>) => void): void;
    (type: "sharedbufferreceived", listener: (event: unknown) => void): void;
  };
  releaseBuffer?: (buffer: ArrayBuffer) => void;
  postMessage?: (message: string) => void;
}

const maximumStartPayloadLength = 65_536,
  bridgeSchema = z.custom<HostBridge>(
    (value) =>
      typeof value === "object" &&
      value !== null &&
      typeof Reflect.get(value, "addEventListener") === "function" &&
      typeof Reflect.get(value, "removeEventListener") === "function",
  ),
  findBridge = () => {
    const chrome: unknown = Reflect.get(globalThis, "chrome");
    if (typeof chrome !== "object" || chrome === null) {
      return undefined;
    }
    return bridgeSchema.safeParse(Reflect.get(chrome, "webview"));
  },
  sendCommand = (message: string): boolean => {
    const bridge = findBridge();
    if (bridge?.success !== true || typeof bridge.data.postMessage !== "function") {
      return false;
    }
    try {
      // WebView2 sends one local message argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(message);
      return true;
    } catch {
      return false;
    }
  },
  // Register and validate ordinary messages consistently; input and shared buffers keep their own failure contracts.
  listenMessage = <Schema extends z.ZodType>(
    schema: Schema,
    receive: (value: z.output<Schema>) => void,
  ) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host listener was registered. */
      };
    }
    const listener = (event: MessageEvent<unknown>) => {
      const parsed = schema.safeParse(event.data);
      if (parsed.success) {
        receive(parsed.data);
      }
    };
    bridge.data.addEventListener("message", listener);
    return () => bridge.data.removeEventListener("message", listener);
  },
  probe = async (
    preview?: string,
  ): Promise<
    | { status: "received"; evidence: z.output<typeof diagnosticResponse> }
    | { status: "unavailable" | "timeout" | "invalid" | "sendFailed" }
  > => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return { status: "unavailable" };
    }
    const channel = bridge.data,
      requestId = crypto.randomUUID().replaceAll("-", "");
    let cleanup: (() => void) | undefined;
    return new Promise<Awaited<ReturnType<typeof probe>>>((resolve) => {
      const receive = ({ data }: MessageEvent<unknown>) => {
          // Other host messages and stale replies cannot complete this request.
          if (
            typeof data !== "object" ||
            data === null ||
            Reflect.get(data, "kind") !== "hostDiagnostics" ||
            Reflect.get(data, "requestId") !== requestId
          ) {
            return;
          }
          const result = diagnosticResponse.safeParse(data);
          resolve(
            result.success ? { evidence: result.data, status: "received" } : { status: "invalid" },
          );
        },
        timer = setTimeout(() => resolve({ status: "timeout" }), 3000);
      cleanup = () => {
        clearTimeout(timer);
        channel.removeEventListener("message", receive);
      };
      channel.addEventListener("message", receive);
      try {
        const command = preview === undefined ? requestId : `${requestId}:${preview}`;
        channel.postMessage?.(`rangbot:diagnostics:${command}`);
      } catch {
        resolve({ status: "sendFailed" });
      }
    }).finally(() => cleanup?.());
  },
  listen = (receive: (counts: z.output<typeof countsSchema>) => void) =>
    listenMessage(countsSchema, receive),
  listenPluginLog = (receive: (entries: z.output<typeof pluginLogSchema>["entries"]) => void) =>
    listenMessage(pluginLogSchema, (message) => receive(message.entries)),
  listenPacketCapture = (
    receive: (capture: z.output<typeof packetCaptureSchema>) => void,
    receiveReplay: (status: z.output<typeof replayStatusSchema>) => void,
  ) =>
    listenMessage(
      z.union([
        packetCaptureSchema,
        z.strictObject({ kind: z.literal("packetReplayStatus"), status: replayStatusSchema }),
      ]),
      (message) => {
        if (message.kind === "packetReplayStatus") {
          receiveReplay(message.status);
        } else {
          receive(message);
        }
      },
    ),
  requestPacketCapture = (
    command:
      | { build: string; region: string; groups: string[] }
      | "save"
      | "discard"
      | "stop"
      | "status"
      | "replay",
  ) => {
    const payload =
      typeof command === "string"
        ? command
        : `start:${command.build}:${command.region}:${command.groups.join(",")}`;
    return sendCommand(`rangbot:capture:${payload}`);
  },
  listenOverlay = (receive: (ok: boolean) => void) =>
    listenMessage(overlayStatusSchema, (message) => receive(message.ok)),
  listenPosition = (
    receive: (status: PositionStatus) => void,
    surface: "timeline" | "alerts" = "timeline",
  ) =>
    listenMessage(
      surface === "timeline"
        ? positionStatusSchema
        : positionStatusSchema.extend({ kind: z.literal("alertPositionStatus") }),
      receive,
    ),
  listenPositionRestore = (
    receive: (ok: boolean) => void,
    surface: "timeline" | "alerts" = "timeline",
  ) =>
    listenMessage(
      surface === "timeline"
        ? positionRestoreSchema
        : positionRestoreSchema.extend({ kind: z.literal("alertPositionRestore") }),
      (message) => receive(message.ok),
    ),
  listenScale = (receive: (ok: boolean) => void) =>
    listenMessage(scaleStatusSchema, (message) => receive(message.ok)),
  setScale = (scale: unknown) => {
    const parsed = overlayScale.schema.safeParse(scale);
    return parsed.success && sendCommand(`rangbot:scale:${parsed.data}`);
  },
  restorePosition = (
    position: unknown,
    surface: "timeline" | "alerts" = "timeline",
    size?: unknown,
  ) => {
    const parsed = z.strictObject({ left: z.int32(), top: z.int32() }).safeParse(position),
      parsedSize = size === undefined ? undefined : surfaceSize.schema.safeParse(size);
    if (!parsed.success || parsedSize?.success === false) {
      return false;
    }
    const dimensions =
      parsedSize?.success === true ? `,${parsedSize.data.width},${parsedSize.data.height}` : "";
    return sendCommand(
      `rangbot:position:${surface === "alerts" ? "alerts:" : ""}set:${parsed.data.left},${parsed.data.top}${dimensions}`,
    );
  },
  setPositioning = (action: "on" | "off" | "cancel", surface: "timeline" | "alerts" = "timeline") =>
    sendCommand(`rangbot:position:${surface === "alerts" ? "alerts:" : ""}${action}`),
  requestStart = (rules: unknown) => {
    const parsed = chatRules.rulesSchema.safeParse(rules);
    if (!parsed.success) {
      return false;
    }
    try {
      const encoded = JSON.stringify(parsed.data);
      if (encoded.length > maximumStartPayloadLength) {
        return false;
      }
      return sendCommand(`rangbot:start:${encoded}`);
    } catch {
      return false;
    }
  },
  requestPositions = (sourceId: string, zoneId: string, request: IssuedPositionRequest) => {
    const bridge = findBridge();
    if (bridge?.success !== true || typeof bridge.data.postMessage !== "function") {
      return;
    }
    try {
      let selection: string;
      if ("actorIds" in request) {
        selection = request.actorIds.join(",");
      } else if ("bnpcId" in request) {
        selection = `npc:${request.bnpcId.toString(16).toUpperCase()}`;
      } else {
        selection = `name:${zoneId}:${request.targetName}`;
      }
      const required = "required" in request ? (request.required?.join(",") ?? "") : "";
      const message = `rangbot:query-positions:${sourceId}|${request.issuedSequence}|${request.requestId}|${request.maxAgeMs}|${request.expiresAtMs}|${request.notBeforeMs ?? 0}|${required}|${selection}`;
      // oxlint-disable-next-line unicorn/require-post-message-target-origin -- WebView2 uses a single argument.
      bridge.data.postMessage(message);
    } catch {
      // An undelivered request follows the ordered session's normal timeout path.
    }
  },
  positionReplyEnvelope = z.strictObject({
    kind: z.literal("positionQueryResult"),
    sourceId: z.string(),
    sequence: z.number(),
    elapsedMs: z.number(),
    // Match the host event budget so a complete native-table reply is not rejected as oversized.
    payload: z.string().max(256 * 1024),
  }),
  positionReplyPayload = z.strictObject(positionQuery.reply),
  readPositionReply = (value: unknown) => {
    if (
      typeof value !== "object" ||
      value === null ||
      Reflect.get(value, "kind") !== "positionQueryResult"
    ) {
      return undefined;
    }
    const envelope = positionReplyEnvelope.safeParse(value);
    if (!envelope.success) {
      return undefined;
    }
    const { payload, ...header } = envelope.data;
    try {
      const reply = positionReplyPayload.parse(JSON.parse(payload));
      return { ...header, ...reply };
    } catch {
      return undefined;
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
          input = inputProtocol.safeParse(readPositionReply(event.data) ?? event.data);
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
            "overlayEvent",
            "tick",
            "reset",
            "sourceLost",
            "combatStateUnavailable",
            "jobGaugeUnavailable",
            "partyRosterUnavailable",
            "positionQueryResult",
            "zoneSnapshot",
            "playerSnapshot",
          ].includes(String(Reflect.get(event.data, "kind")))
        ) {
          receive("invalid");
        }
      };
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.data.addEventListener("message", onMessage);
    onConnecting();
    if (!startRequest()) {
      receive("invalid");
    }
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  clearOverlays = (surface?: "timeline" | "alerts") => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return undefined;
    }
    try {
      const message = surface === undefined ? "rangbot:clear" : `rangbot:surface-clear:${surface}`;
      // WebView2's postMessage takes one argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(message);
      return true;
    } catch {
      return false;
    }
  },
  connectSurfaces = (
    receive: (surface: "timeline" | "alerts", buffer: ArrayBuffer) => void,
    acknowledge: (surface: "timeline" | "alerts", frameId: number, ok: boolean) => void,
    fail: () => void,
  ) => {
    const result = findBridge();
    if (result === undefined || !result.success || result.data.postMessage === undefined) {
      return () => {
        /* No native surface bridge was registered. */
      };
    }
    const bridge = result.data,
      buffers: ArrayBuffer[] = [],
      received = new Set<string>(),
      timeout = globalThis.setTimeout(() => {
        if (received.size !== 2) {
          fail();
        }
      }, 3000),
      metadata = z.strictObject({
        kind: z.literal("overlayBuffer"),
        surface: z.enum(["timeline", "alerts"]),
        capacity: z.literal(5_760_000),
      }),
      shared = (event: unknown) => {
        const parsed = z
          .object({
            additionalData: metadata,
            getBuffer: z.custom<() => ArrayBuffer>((value) => typeof value === "function"),
          })
          .safeParse(event);
        if (!parsed.success) {
          fail();
          return;
        }
        try {
          const buffer = parsed.data.getBuffer.call(event);
          if (
            !(buffer instanceof ArrayBuffer) ||
            buffer.byteLength !== parsed.data.additionalData.capacity
          ) {
            fail();
            return;
          }
          buffers.push(buffer);
          received.add(parsed.data.additionalData.surface);
          receive(parsed.data.additionalData.surface, buffer);
        } catch {
          fail();
        }
      },
      presented = ({ data }: MessageEvent<unknown>) => {
        const parsed = z
          .strictObject({
            kind: z.literal("surfacePresented"),
            surface: z.enum(["timeline", "alerts"]),
            frameId: z.number().int().positive(),
            ok: z.boolean(),
          })
          .safeParse(data);
        if (parsed.success) {
          acknowledge(parsed.data.surface, parsed.data.frameId, parsed.data.ok);
        }
      };
    bridge.addEventListener("sharedbufferreceived", shared);
    bridge.addEventListener("message", presented);
    try {
      // WebView2 shares pixel memory once; subsequent messages contain metadata only.
      bridge.postMessage?.("rangbot:surfaces:connect");
    } catch {
      fail();
    }
    return () => {
      globalThis.clearTimeout(timeout);
      bridge.removeEventListener("sharedbufferreceived", shared);
      bridge.removeEventListener("message", presented);
      for (const buffer of buffers) {
        bridge.releaseBuffer?.(buffer);
      }
    };
  },
  listenSurfacePreview = (receive: (surface: "timeline" | "alerts", ok: boolean) => void) =>
    listenMessage(
      z.strictObject({
        kind: z.literal("surfacePreviewStatus"),
        surface: z.enum(["timeline", "alerts"]),
        ok: z.boolean(),
      }),
      (message) => receive(message.surface, message.ok),
    ),
  previewSurface = (surface: "timeline" | "alerts") =>
    sendCommand(`rangbot:surface-preview:${surface}`),
  postSurface = (frame: unknown) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || bridge.data.postMessage === undefined) {
      return undefined;
    }
    try {
      // Only the local host receives the frame descriptor; pixels stay in shared memory.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`rangbot:surface:${JSON.stringify(frame)}`);
      return true;
    } catch {
      return false;
    }
  },
  cancelPositionQuery = (sourceId: string, requestId: string) =>
    sendCommand(`rangbot:cancel-position-query:${sourceId}|${requestId}`),
  hostClient = {
    cancelPositionQuery,
    listenSurfacePreview,
    previewSurface,
    connectSurfaces,
    postSurface,
    listen,
    listenInput,
    listenOverlay,
    listenPacketCapture,
    listenPluginLog,
    listenPosition,
    listenPositionRestore,
    listenScale,
    probe,
    requestPacketCapture,
    requestPositions,
    requestStart,
    restorePosition,
    clearOverlays,
    setPositioning,
    setScale,
  };

export { hostClient };
export type PositionStatus = Omit<z.infer<typeof positionStatusSchema>, "kind">;
